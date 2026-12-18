#!/usr/bin/env python3
# Run ON THE PANEL: python3 list-entities.py http://HA_IP:8123
# Logs in through Home Assistant's trusted_networks provider (proves auto-login works for this panel)
# and prints light, switch and media_player entities you can put in config.js.
import json, sys, urllib.request, urllib.parse
B = sys.argv[1].rstrip("/"); CID = B + "/"
def post(path, data, form=False):
    body = urllib.parse.urlencode(data).encode() if form else json.dumps(data).encode()
    h = {"Content-Type": "application/x-www-form-urlencoded" if form else "application/json"}
    return json.load(urllib.request.urlopen(urllib.request.Request(B + path, body, h), timeout=15))
f = post("/auth/login_flow", {"client_id": CID, "handler": ["trusted_networks", None], "redirect_uri": CID})
if f.get("type") != "create_entry":
    sys.exit("AUTO-LOGIN FAILED: Home Assistant did not log this panel in automatically (got %r).\n"
             "Check trusted_networks / trusted_users / allow_bypass_login in configuration.yaml (see README)." % f.get("type"))
print("auto-login OK")
tok = post("/auth/token", {"grant_type": "authorization_code", "code": f["result"], "client_id": CID}, form=True)["access_token"]
st = json.load(urllib.request.urlopen(urllib.request.Request(B + "/api/states", headers={"Authorization": "Bearer " + tok}), timeout=20))
for dom in ("light", "switch", "media_player"):
    print("\n# %s" % dom)
    for s in sorted(st, key=lambda s: s["entity_id"]):
        if s["entity_id"].startswith(dom + ".") and s["state"] != "unavailable":
            print("%-55s %s" % (s["entity_id"], s["attributes"].get("friendly_name", "")))
