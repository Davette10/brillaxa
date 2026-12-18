// Brillaxa panel config. setup.sh writes config.js from this file; you can also edit it by hand.
// After changing it on a panel: systemctl restart switch_ui_app
.pragma library

// Home Assistant address, as the panel reaches it (no trailing slash)
var haUrl = "http://homeassistant.local:8123"
// Dashboard opened by the "Full HA >" button (path part of its URL)
var dashboardPath = "/lovelace/0"

// Light tiles. entity: one HA entity id (light.* or switch.*) or a list of them, e.g.
//   { name: "Lamps", entity: ["light.lamp_1", "light.lamp_2"] }
var lights = [
    { name: "Kitchen", entity: "light.kitchen" },
    { name: "Living Room", entity: "light.living_room" }
]

// Media rooms (media_player entities). defaultMedia is shown when nothing is playing.
var defaultMedia = "media_player.living_room"
var media = [
    { name: "Living Room", entity: "media_player.living_room" }
]
