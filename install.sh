#!/bin/zsh
# Brillaxa installer. Usage: ./install.sh <panel-ip>     (run ./setup.sh first)
# Stops at the first problem. Never writes /data/switch-ui/switch-ui (the stock Brilliant UI).
set -e
IP="$1"
[[ -n "$IP" ]] || { echo "usage: $0 <panel-ip>"; exit 1; }
HERE="${0:A:h}"; CFG="$HERE/panels/$IP"; KEY=${BRILLAXA_KEY:-$HOME/.ssh/brillaxa_ed25519}
[[ -f "$CFG/config.js" ]] || { echo "No $CFG/config.js. Run ./setup.sh first."; exit 1; }
P(){ ssh -i $KEY -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=8 root@"$IP" "$@"; }

echo "== 1. Preflight"
P true || { echo "SSH key login failed. Run ./setup.sh first."; exit 1; }
P "ostree admin status | sed -n 2p"
if P "ostree admin status" | grep -qi -e staged -e pending; then
  echo "STOP: a Brilliant update is staged. Reboot the panel once so it applies, then run this again."; exit 1
fi
P "cat > /run/brillaxa_patch.py" < "$HERE/panel/brillaxa_patch.py"
if ! P "python3 /run/brillaxa_patch.py /data/switch-ui/switch-ui /run/brillaxa-test.bin >/dev/null; r=\$?; rm -f /run/brillaxa-test.bin; exit \$r"; then
  echo "STOP: this panel's firmware is not supported by this version of Brillaxa. Nothing was changed."; exit 1
fi
echo "   firmware supported"

echo "== 2. Backup of the panel-unique parts to ~/brillaxa-backup-$IP/"
B=~/brillaxa-backup-$IP; mkdir -p "$B"; chmod 700 "$B"
P "dd if=/dev/mmcblk0 bs=1M count=10 2>/dev/null | gzip -1" > "$B/01-bootarea-0-10MiB.img.gz"
P "dd if=/dev/mmcblk0boot0 bs=1M 2>/dev/null | gzip -1"     > "$B/02-mmcblk0boot0.img.gz"
P "dd if=/dev/mmcblk0boot1 bs=1M 2>/dev/null | gzip -1"     > "$B/03-mmcblk0boot1.img.gz"
P "dd if=/dev/mmcblk0p2 bs=1M 2>/dev/null | gzip -1"        > "$B/04-p2-device_variables.img.gz"
P "tar -cf - /etc /home /var/lib 2>/dev/null | gzip -1"     > "$B/05-files-etc-home-varlib.tar.gz"
chmod 600 "$B"/*
for f in "$B"/*.gz; do gzip -t "$f"; done
(cd "$B" && shasum -a 256 *.gz > SHA256SUMS)
echo "   backup ok ($(du -sh "$B" | cut -f1)). It contains the panel's device key: keep it private."

echo "== 3. Block Brilliant OTA updates"
P "mkdir -p /etc/systemd/system/update_manager.service.d"
P "cat > /etc/systemd/system/update_manager.service.d/10-no-ota.conf" < "$HERE/systemd/10-no-ota.conf"
P "systemctl daemon-reload; systemctl restart update_manager"

echo "== 4. Copy files"
P "mkdir -p /etc/ha-panel /var/lib/ha-panel/profile"
for f in HaView.qml HaWeb.qml run-ui.sh brillaxa_patch.py chromium-flags; do
  P "cat > /etc/ha-panel/$f" < "$HERE/panel/$f"
done
P "cat > /etc/ha-panel/config.js" < "$CFG/config.js"
P "cat > /etc/ha-panel/timezone" < "$CFG/timezone"
P "chmod 755 /etc/ha-panel/run-ui.sh"

echo "== 5. Build the patched UI copy"
P "python3 /etc/ha-panel/brillaxa_patch.py /data/switch-ui/switch-ui /var/lib/ha-panel/switch-ui"
P "sha256sum /var/lib/ha-panel/switch-ui | cut -c1-64 > /etc/ha-panel/patched.sha256"

echo "== 6. Switch the UI service to the Brillaxa launcher (screen goes dark ~30 s)"
P "mkdir -p /etc/systemd/system/switch_ui_app.service.d"
P "cat > /etc/systemd/system/switch_ui_app.service.d/50-ha-panel.conf" < "$HERE/systemd/50-ha-panel.conf"
P "systemctl daemon-reload; rm -f /run/ha-panel-starts; systemctl reset-failed switch_ui_app; systemctl restart switch_ui_app"
sleep 30
EXE=$(P 'readlink /proc/$(systemctl show -p MainPID --value switch_ui_app)/exe')
if [[ "$EXE" == /var/lib/ha-panel/switch-ui ]]; then
  echo "== Done. Tap the panel: the Home Assistant page should appear."
else
  echo "== The panel is running the stock UI. See: ssh root@$IP 'journalctl -u switch_ui_app | grep ha-panel:'"
fi
