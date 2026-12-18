# Brillaxa

**A fast Home Assistant page for Brilliant smart home panels, built into the Brilliant UI.**

[![Buy Me A Coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-ffdd00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black)](https://www.buymeacoffee.com/davette10)

Brillaxa adds a Home Assistant page to the Brilliant panel's home screen. The panel keeps everything it already does: physical sliders, Brilliant screens and the clock. You also get:

- **Media:** a room switcher, album art, previous / play-pause / next, and drag-to-set volume for any `media_player`, including Sonos.
- **Lights:** tap a tile to switch it, drag sideways to dim. A tile can control one light or a group.
- **Full HA:** one tap opens your normal Home Assistant dashboard.
- **Automatic login** through Home Assistant's `trusted_networks`. No token is stored on the panel.
- **Stays put:** the page opens after boot and comes back when the screen wakes.

The page is native Qt/QML, drawn by the panel's own UI, not a web browser. That matters on this hardware: the panel's built-in browser is Chromium 87 on an i.MX6. Home Assistant sends browsers that old its slow legacy build, so a web dashboard runs at a few frames per second. The native page responds immediately.

> **Not affiliated with Brilliant NextGen Inc.** This is an unofficial community mod. Use at your own risk; it may void your warranty. Read [What it changes](#what-it-changes) before installing.

## Requirements

- A Brilliant Control panel on firmware **v26.12.02.1**. Other versions are detected and refused, and nothing is changed.
- Root SSH access to the panel. Brillaxa doesn't cover how to enable it.
- Home Assistant reachable from the panel's network.
- A Mac or Linux computer with `zsh`, `ssh` and `python3`.

## Setup

### 1. Auto-login in Home Assistant

The panel logs in as a Home Assistant user without a password, but only from the panel's IP address. Do this once per panel:

1. In Home Assistant, create a user for the panels, e.g. `panel`. A non-admin user is enough. Note its **user ID**: open Settings → People → Users with Advanced mode on, or Developer tools.
2. Give each panel a **fixed IP** in your router (DHCP reservation).
3. Add this to `configuration.yaml` and restart Home Assistant:

```yaml
homeassistant:
  auth_providers:
    - type: trusted_networks
      trusted_networks:
        - 192.168.1.50/32        # panel 1 (use /32 = exactly this IP)
        - 192.168.1.51/32        # panel 2
      trusted_users:
        192.168.1.50/32: YOUR_PANEL_USER_ID
        192.168.1.51/32: YOUR_PANEL_USER_ID
      allow_bypass_login: true
    - type: homeassistant          # keep this, or normal password login stops working
```

Security: anything at those IP addresses gets that user's access to Home Assistant. Use exact `/32` addresses, a non-admin user, and fixed IPs.

### 2. Configure a panel

```bash
git clone https://github.com/Davette10/brillaxa.git && cd brillaxa
```

```bash
./setup.sh
```

`setup.sh` does the following:

1. Asks for the **panel IP**.
2. Sets up SSH key login. You type the panel's root password once; it isn't stored.
3. Asks for your **Home Assistant URL** as the panel reaches it (e.g. `http://192.168.1.10:8123`). Use an IP address; the panel may not resolve `.local` names.
4. Asks for the **dashboard path** opened by "Full HA" (e.g. `/lovelace/0`) and your **time zone**.
5. **Tests auto-login from the panel.** If it fails, fix step 1 and run setup again.
6. Writes `panels/<panel-ip>/config.js` and lists your lights, switches and media players in `panels/<panel-ip>/entities.txt`.

Then edit `panels/<panel-ip>/config.js` to choose your tiles and rooms:

```js
var lights = [
    { name: "Lamps",   entity: ["light.lamp_1", "light.lamp_2"] },   // one tile, two lights
    { name: "Kitchen", entity: "light.kitchen" }
]
var defaultMedia = "media_player.kitchen"
var media = [
    { name: "Kitchen", entity: "media_player.kitchen" },
    { name: "Patio",   entity: "media_player.patio" }
]
```

The page fits about 8 light tiles; keep the list short. The media card shows the first room that is playing, or `defaultMedia` when none is.

### 3. Install

```bash
./install.sh PANEL_IP
```

The installer does the following:

1. **Checks** the firmware is supported. It test-patches in RAM and stops without changing anything if the firmware differs.
2. **Backs up** the panel-unique partitions and `/etc`, `/home`, `/var/lib` to `~/brillaxa-backup-<ip>/`, then verifies the backup. It contains the panel's device key, so keep it private.
3. **Blocks Brilliant OTA updates**, so an update can't remove the mod.
4. **Copies** the files, **builds** a patched copy of the UI, and switches the UI service to it.

The screen goes dark for about 30 seconds. Then tap it: the Home Assistant page appears.

To change the config later, edit `panels/<ip>/config.js` and run `./install.sh <ip>` again. Or edit `/etc/ha-panel/config.js` on the panel and run `systemctl restart switch_ui_app`.

## Using it

- On the Brilliant home screen, the **Home Assistant** button opens the page.
- **< Brilliant** (top left) goes back to the normal Brilliant screens.
- **Full HA >** (top right) opens your HA dashboard in the built-in browser. It's slow; it's meant for occasional use. **< Lights** closes it and frees its memory.
- **Light tiles:** tap to switch, drag sideways to dim. **All off** is in the Lights header.
- **Media:** use ‹ › or tap the room name to pick a room; drag the volume bar.

## What it changes

Brillaxa never modifies Brilliant's files. Everything it adds lives in `/etc` and `/var`, which survive reboots:

| Path | Purpose |
|---|---|
| `/etc/ha-panel/` | Page (`HaView.qml`, `HaWeb.qml`), `config.js`, launcher `run-ui.sh`, patcher, time zone. |
| `/var/lib/ha-panel/switch-ui` | Patched **copy** of the Brilliant UI. The original `/data/switch-ui/switch-ui` is untouched. |
| `/etc/systemd/system/switch_ui_app.service.d/50-ha-panel.conf` | Starts the UI through the Brillaxa launcher. |
| `/etc/systemd/system/update_manager.service.d/10-no-ota.conf` | **Blocks Brilliant updates.** You won't get Brilliant fixes, security fixes included, while it is in place. |

How the patch works:

- The Brilliant home screen is QML compressed inside the UI binary.
- `brillaxa_patch.py` reads that QML from **your own panel's binary**, inserts the button and a loader for `/etc/ha-panel/HaView.qml`, and writes a patched copy. It also disables the precompiled version of that one screen, so Qt uses the patched source.
- It refuses any home screen it doesn't recognise. No Brilliant code is included in this repository.

### Safety nets

The launcher runs the **stock** UI instead of the patched copy when:

- the file `/etc/ha-panel/disable` exists (kill switch);
- the stock UI isn't the build the patch was made for, for example after an update;
- the patched copy fails its hash check;
- the UI started 3 times in 10 minutes (crash guard).

The crash guard matters because Brilliant's UI service reboots the panel after 6 starts in 2 minutes.

If `HaView.qml` has an error, the Home Assistant page is simply empty and the Brilliant UI keeps working.

## Undo

Use the stock UI for now (Brillaxa stays installed):

```bash
ssh root@PANEL_IP 'touch /etc/ha-panel/disable; systemctl restart switch_ui_app'
```

Remove Brillaxa from the UI:

```bash
ssh root@PANEL_IP 'rm /etc/systemd/system/switch_ui_app.service.d/50-ha-panel.conf; systemctl daemon-reload; systemctl restart switch_ui_app'
```

Re-enable Brilliant updates:

```bash
ssh root@PANEL_IP 'rm /etc/systemd/system/update_manager.service.d/10-no-ota.conf; systemctl daemon-reload; systemctl restart update_manager'
```

After a Brilliant update, the launcher detects the new UI and runs stock automatically. An update also replaces `/home`, which removes your SSH key.

## Troubleshooting

- **"Login failed – retrying"** at the top of the page: auto-login isn't set up for this panel's IP. Run `python3 /run/list-entities.py http://HA:8123` on the panel (setup copies it there) to see the exact error.
- **No Home Assistant button / page:** check the launcher log:

```bash
ssh root@PANEL_IP 'journalctl -u switch_ui_app | grep -e ha-panel: -e HaView'
```

- **Time in "Full HA" is off by hours:** set your zone in `/etc/ha-panel/timezone` and restart the UI. The panel's Linux runs on UTC.
- **Never** restart the UI service many times in a row: 6 starts in 2 minutes reboots the panel.

## Tools

- `tools/list-entities.py`: run on a panel; tests auto-login and lists entities.
- `tools/tap.py X Y`: taps the touchscreen at X Y (720×1280 pixels), for testing over SSH.
- `tools/fb2png.py RAW OUT 0`: converts a framebuffer dump into a PNG. Dump the screen with:

```bash
ssh root@PANEL_IP 'cat /dev/fb0' > screen.raw
```

## Support

If Brillaxa made your panel better, you can [buy me a coffee](https://www.buymeacoffee.com/davette10).

## License

MIT for the Brillaxa code in this repository. Brilliant and its firmware belong to their owners.
