#!/bin/sh
# Brillaxa launcher for switch_ui_app (installed via drop-in switch_ui_app.service.d/50-ha-panel.conf).
# Runs the patched switch-ui (Brilliant UI + Home Assistant view) when safe, else the stock one.
# Falls back to stock when:
#   - /etc/ha-panel/disable exists (manual kill switch)
#   - the stock binary is not the version the patch was made for (e.g. after an OTA)
#   - the patched binary is missing or its hash does not match /etc/ha-panel/patched.sha256
#   - the UI was started 3+ times in the last 10 minutes (crash loop guard)
STOCK=/data/switch-ui/switch-ui
PATCHED=/var/lib/ha-panel/switch-ui
STOCK_SHA=d43fa6998d3cd611a1784c3d0f6196fcf9cdddbe20747026564e74efd4745a31
LOG=/run/ha-panel-starts

now=$(date +%s)
recent=$(awk -v n="$now" '$1 > n - 600' "$LOG" 2>/dev/null | wc -l)
recent=$((recent + 0))
echo "$now" >> "$LOG"

use_patched=1
[ -e /etc/ha-panel/disable ] && use_patched=0 && echo "ha-panel: disabled by /etc/ha-panel/disable"
[ "$recent" -ge 2 ] && use_patched=0 && echo "ha-panel: $recent recent starts, using stock"
if [ "$use_patched" = 1 ]; then
  [ -x "$PATCHED" ] || { use_patched=0; echo "ha-panel: patched binary missing"; }
fi
if [ "$use_patched" = 1 ]; then
  [ "$(sha256sum "$STOCK" | cut -c1-64)" = "$STOCK_SHA" ] || { use_patched=0; echo "ha-panel: stock binary changed, using stock"; }
fi
if [ "$use_patched" = 1 ]; then
  [ "$(sha256sum "$PATCHED" | cut -c1-64)" = "$(cat /etc/ha-panel/patched.sha256 2>/dev/null)" ] || { use_patched=0; echo "ha-panel: patched hash mismatch"; }
fi

if [ "$use_patched" = 1 ]; then
  echo "ha-panel: starting patched UI"
  # Browser clock: panel Linux runs on UTC; HA view needs local time (file holds e.g. America/New_York)
  [ -s /etc/ha-panel/timezone ] && export TZ="$(cat /etc/ha-panel/timezone)"
  export QTWEBENGINE_CHROMIUM_FLAGS="$(cat /etc/ha-panel/chromium-flags 2>/dev/null)"
  exec "$PATCHED"
fi
exec "$STOCK"
