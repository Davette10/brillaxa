#!/bin/zsh
# Brillaxa setup: run on your Mac/Linux computer, once per panel.
# Sets up SSH key login, asks for your Home Assistant details, checks auto-login from the panel,
# and writes panels/<panel-ip>/config.js. Then run ./install.sh <panel-ip>.
set -e
HERE="${0:A:h}"; KEY=~/.ssh/brillaxa_ed25519
print -n "Panel IP address: "; read IP
[[ -n "$IP" ]] || exit 1
P(){ ssh -i $KEY -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=8 root@"$IP" "$@"; }

echo "\n== SSH key"
[[ -f $KEY ]] || ssh-keygen -t ed25519 -N "" -C brillaxa -f $KEY
if ! P true 2>/dev/null; then
  echo "Type the panel's root password once (it is not stored):"
  ssh-copy-id -i $KEY.pub root@"$IP"
fi
P true && echo "key login OK"

echo "\n== Home Assistant"
print -n "Home Assistant URL as the panel reaches it, e.g. http://192.168.1.10:8123 : "; read HA
HA="${HA%/}"
[[ "$HA" =~ '^https?://[A-Za-z0-9.:_-]+$' ]] || { echo "That doesn't look like http://host:port"; exit 1; }
print -n "Dashboard path for the 'Full HA' button [/lovelace/0]: "; read DASH
DASH="${DASH:-/lovelace/0}"
TZDEF=$(readlink /etc/localtime 2>/dev/null | sed 's|.*zoneinfo/||')
print -n "Time zone [${TZDEF:-America/New_York}]: "; read TZN
TZN="${TZN:-${TZDEF:-America/New_York}}"

echo "\n== Checking auto-login from the panel and listing entities"
OUT="$HERE/panels/$IP"; mkdir -p "$OUT"
if ! P "cat > /run/list-entities.py; python3 /run/list-entities.py '$HA'" < "$HERE/tools/list-entities.py" > "$OUT/entities.txt"; then
  cat "$OUT/entities.txt"; echo "\nFix auto-login (README, 'Auto-login'), then run setup again."; exit 1
fi
head -1 "$OUT/entities.txt"

sed -e "s|^var haUrl = .*|var haUrl = \"$HA\"|" -e "s|^var dashboardPath = .*|var dashboardPath = \"$DASH\"|" \
    "$HERE/panel/config.example.js" > "$OUT/config.js"
echo "$TZN" > "$OUT/timezone"
echo "\nWrote $OUT/config.js"
echo "Your entities are listed in $OUT/entities.txt."
echo "Now edit the 'lights' and 'media' lists in config.js, then run: ./install.sh $IP"
