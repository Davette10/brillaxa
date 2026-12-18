// Brillaxa: native Home Assistant page (media + lights) for the Brilliant home screen. Loaded by the patched
// switch-ui from /etc/ha-panel/HaView.qml. Config: config.js. Full HA web view: HaWeb.qml.
// Talks to HA over its websocket API; logs in through HA's trusted_networks provider.
import QtQuick 2.9
import QtWebSockets 1.1
import "config.js" as Cfg

Rectangle {
    id: root
    signal backRequested()
    color: "#0f1115"

    property var st: ({})        // entity_id -> { s: state, a: attributes }
    property int rev: 0          // bumped on every state change so bindings refresh
    property bool connected: false
    property int nextId: 1
    readonly property string clientId: Cfg.haUrl + "/"
    property string mediaEnt: ""   // selected media player
    property bool mediaPicked: false

    // ---------- state ----------
    function ids(e) { return typeof e === "string" ? [e] : e }
    function raw(e) { return st[e] || { s: "unavailable", a: {} } }
    function attr(e, k) { rev; var a = raw(e).a; return a && a[k] !== undefined ? a[k] : null }
    function stateOf(e) { rev; return raw(e).s }
    // Light tile: on if any entity is on; brightness = average of those on (0-255, -1 unknown).
    function info(e) {
        rev
        var l = ids(e), on = 0, avail = 0, sum = 0, nb = 0
        for (var i = 0; i < l.length; i++) {
            var o = raw(l[i])
            if (o.s !== "unavailable") avail++
            if (o.s === "on") { on++; if (o.a && o.a.brightness > 0) { sum += o.a.brightness; nb++ } }
        }
        return { s: avail === 0 ? "unavailable" : (on > 0 ? "on" : "off"), b: nb ? sum / nb : -1 }
    }
    function onCount() {
        rev; var n = 0
        for (var i = 0; i < Cfg.lights.length; i++) if (info(Cfg.lights[i].entity).s === "on") n++
        return n
    }
    function setLocal(e, s, attrs) {
        var o = st[e] || { s: "unavailable", a: {} }
        if (s !== undefined && s !== null) o.s = s
        if (attrs) for (var k in attrs) o.a[k] = attrs[k]
        st[e] = o; rev++
    }
    function mediaName(e) {
        for (var i = 0; i < Cfg.media.length; i++) if (Cfg.media[i].entity === e) return Cfg.media[i].name
        return e
    }
    function pickMedia() {   // first playing room, else the default
        if (mediaPicked) return
        for (var i = 0; i < Cfg.media.length; i++)
            if (raw(Cfg.media[i].entity).s === "playing") { mediaEnt = Cfg.media[i].entity; return }
        mediaEnt = Cfg.defaultMedia
    }
    function stepMedia(d) {
        var i = 0
        for (var j = 0; j < Cfg.media.length; j++) if (Cfg.media[j].entity === mediaEnt) i = j
        mediaEnt = Cfg.media[(i + d + Cfg.media.length) % Cfg.media.length].entity
        mediaPicked = true
    }

    // ---------- commands ----------
    function send(o) { o.id = nextId++; ws.sendTextMessage(JSON.stringify(o)) }
    function call(domain, service, target, data) {
        if (!connected) return
        var o = { type: "call_service", domain: domain, service: service, target: { entity_id: target } }
        if (data) o.service_data = data
        send(o)
    }
    function toggle(e) {
        var cur = info(e).s, l = ids(e)
        for (var i = 0; i < l.length; i++) setLocal(l[i], cur === "on" ? "off" : "on")
        call("homeassistant", cur === "on" ? "turn_off" : "turn_on", l)
    }
    function setBrightness(e, pct) {
        var l = ids(e)
        for (var i = 0; i < l.length; i++) setLocal(l[i], pct > 0 ? "on" : "off", { brightness: Math.round(pct * 2.55) })
        if (pct > 0) call("light", "turn_on", l, { brightness_pct: pct })
        else call("light", "turn_off", l)
    }
    function allOff() {
        var all = []
        for (var i = 0; i < Cfg.lights.length; i++) all = all.concat(ids(Cfg.lights[i].entity))
        for (var j = 0; j < all.length; j++) setLocal(all[j], "off")
        call("homeassistant", "turn_off", all)
    }
    function playPause() {
        var s = stateOf(mediaEnt)
        setLocal(mediaEnt, s === "playing" ? "paused" : "playing")
        call("media_player", "media_play_pause", mediaEnt)
    }
    function setVolume(pct) {
        setLocal(mediaEnt, null, { volume_level: pct / 100 })
        call("media_player", "volume_set", mediaEnt, { volume_level: pct / 100 })
    }

    // ---------- connection: trusted_networks login -> token -> websocket ----------
    function post(path, body, form, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE) return
            var r = null
            try { r = JSON.parse(x.responseText) } catch (err) {}
            cb(x.status === 200 ? r : null)
        }
        x.open("POST", Cfg.haUrl + path)
        x.setRequestHeader("Content-Type", form ? "application/x-www-form-urlencoded" : "application/json")
        x.send(body)
    }
    function connectHa() {
        status.text = "Connecting…"
        post("/auth/login_flow", JSON.stringify({ client_id: clientId, handler: ["trusted_networks", null],
                                                  redirect_uri: clientId }), false, function(f) {
            if (!f || f.type !== "create_entry") { fail("Login failed"); return }
            post("/auth/token", "grant_type=authorization_code&client_id=" + encodeURIComponent(clientId)
                 + "&code=" + encodeURIComponent(f.result), true, function(t) {
                if (!t || !t.access_token) { fail("Token failed"); return }
                ws.token = t.access_token
                ws.active = false
                ws.active = true
            })
        })
    }
    function fail(msg) { connected = false; status.text = msg + " – retrying"; retry.restart() }
    Timer { id: retry; interval: 5000; onTriggered: connectHa() }
    Timer { id: pickTimer; interval: 1500; onTriggered: root.pickMedia() }
    Component.onCompleted: connectHa()

    WebSocket {
        id: ws
        property string token: ""
        url: Cfg.haUrl.replace("http", "ws") + "/api/websocket"
        active: false
        onStatusChanged: {
            if (status === WebSocket.Error || status === WebSocket.Closed) {
                if (root.connected || status === WebSocket.Error) root.fail("Disconnected")
            }
        }
        onTextMessageReceived: {
            var m = JSON.parse(message)
            if (m.type === "auth_required") {
                sendTextMessage(JSON.stringify({ type: "auth", access_token: token }))
            } else if (m.type === "auth_ok") {
                root.connected = true; status.text = ""
                var sub = []
                for (var i = 0; i < Cfg.lights.length; i++) sub = sub.concat(root.ids(Cfg.lights[i].entity))
                for (var j = 0; j < Cfg.media.length; j++) sub.push(Cfg.media[j].entity)
                root.send({ type: "subscribe_entities", entity_ids: sub })
                pickTimer.restart()
            } else if (m.type === "auth_invalid") {
                root.fail("Auth rejected")
            } else if (m.type === "event" && m.event) {
                // HA's compact format: a = full states, c = changes ("+" added/changed, "-" removed attrs)
                var ev = m.event, e
                if (ev.a) for (e in ev.a) { root.st[e] = { s: ev.a[e].s, a: ev.a[e].a || {} } }
                if (ev.c) for (e in ev.c) {
                    var o = root.st[e] || { s: "unavailable", a: {} }
                    var p = ev.c[e]["+"], mi = ev.c[e]["-"]
                    if (p && p.s !== undefined) o.s = p.s
                    if (p && p.a) for (var k in p.a) o.a[k] = p.a[k]
                    if (mi && mi.a) for (var q = 0; q < mi.a.length; q++) delete o.a[mi.a[q]]
                    root.st[e] = o
                }
                root.rev++
            } else if (m.type === "result" && !m.success) {
                console.log("HA error: " + JSON.stringify(m.error))
            }
        }
    }

    // ---------- UI ----------
    Rectangle {
        id: bar
        width: parent.width; height: 44
        color: "#202020"
        Text { x: 24; anchors.verticalCenter: parent.verticalCenter; text: "< Brilliant"; color: "white"; font.pixelSize: 16 }
        MouseArea { width: parent.width / 2; height: parent.height; onClicked: root.backRequested() }
        Text { id: status; anchors.centerIn: parent; color: "#e0a040"; font.pixelSize: 11 }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter
            text: "Full HA >"; color: "#bbbbbb"; font.pixelSize: 14
        }
        MouseArea { anchors.right: parent.right; width: parent.width / 2; height: parent.height; onClicked: web.active = true }
    }

    // ----- Media card -----
    Rectangle {
        id: media
        readonly property string ms: root.stateOf(root.mediaEnt)
        readonly property bool playing: ms === "playing"
        readonly property bool hasMedia: ms === "playing" || ms === "paused"
        property real dragVol: -1
        readonly property real vol: dragVol >= 0 ? dragVol : Math.round((root.attr(root.mediaEnt, "volume_level") || 0) * 100)
        anchors.top: bar.bottom; anchors.topMargin: 10
        x: 12; width: parent.width - 24; height: 186; radius: 16
        color: "#1c1f26"; border.color: "#2a2e36"

        // room switcher
        Item {
            id: roomRow
            width: parent.width; height: 40
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "‹"; color: "#9aa0aa"; font.pixelSize: 26 }
            MouseArea { width: 56; height: parent.height; onClicked: root.stepMedia(-1) }
            Text {
                anchors.centerIn: parent
                text: root.mediaName(root.mediaEnt) + "  ▾"; color: "white"; font.pixelSize: 15; font.bold: true
            }
            MouseArea { x: 56; width: parent.width - 112; height: parent.height; onClicked: picker.visible = true }
            Text { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: "#9aa0aa"; font.pixelSize: 26 }
            MouseArea { anchors.right: parent.right; width: 56; height: parent.height; onClicked: root.stepMedia(1) }
        }

        Rectangle {
            id: art
            x: 14; y: 44; width: 84; height: 84; radius: 10; color: "#2a2e36"; clip: true
            Image {
                anchors.fill: parent
                asynchronous: true; cache: true; fillMode: Image.PreserveAspectCrop
                sourceSize.width: 168; sourceSize.height: 168
                readonly property var pic: root.attr(root.mediaEnt, "entity_picture")
                source: media.hasMedia && pic ? (pic.indexOf("http") === 0 ? pic : Cfg.haUrl + pic) : ""
            }
            Text { anchors.centerIn: parent; text: "♪"; color: "#5a606a"; font.pixelSize: 30; visible: !media.hasMedia }
        }
        Column {
            x: art.x + art.width + 12; y: 48; width: parent.width - x - 14; spacing: 2
            Text {
                width: parent.width; elide: Text.ElideRight; color: "white"; font.pixelSize: 15; font.bold: true
                text: media.hasMedia ? (root.attr(root.mediaEnt, "media_title") || "—") :
                      (media.ms === "unavailable" ? "Unavailable" : "Nothing playing")
            }
            Text {
                width: parent.width; elide: Text.ElideRight; color: "#9aa0aa"; font.pixelSize: 13
                text: media.hasMedia ? (root.attr(root.mediaEnt, "media_artist") || root.attr(root.mediaEnt, "media_album_name") || "") : ""
            }
        }
        // transport controls
        Row {
            x: art.x + art.width + 4; y: 94; spacing: 6
            Repeater {
                model: [ { t: "prev" }, { t: "play" }, { t: "next" } ]
                delegate: Rectangle {
                    width: 52; height: 36; radius: 18
                    color: modelData.t === "play" ? "#3d7bd9" : "#2a2e36"
                    Canvas {   // drawn once; no font glyph dependency
                        anchors.centerIn: parent; width: 22; height: 16
                        property bool pl: media.playing
                        onPlChanged: requestPaint()
                        onPaint: {
                            var c = getContext("2d"); c.reset(); c.fillStyle = "white"
                            function tri(x0, dir) { c.beginPath(); c.moveTo(x0, 0); c.lineTo(x0 + 8 * dir, 8); c.lineTo(x0, 16); c.closePath(); c.fill() }
                            if (modelData.t === "play") {
                                if (pl) { c.fillRect(5, 0, 4, 16); c.fillRect(13, 0, 4, 16) } else tri(7, 1)
                            } else if (modelData.t === "next") { tri(3, 1); tri(11, 1) }
                            else { tri(19, -1); tri(11, -1) }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (modelData.t === "play") root.playPause()
                            else root.call("media_player", modelData.t === "next" ? "media_next_track" : "media_previous_track", root.mediaEnt)
                        }
                    }
                }
            }
        }
        // volume: drag sideways
        Rectangle {
            x: 14; y: 140; width: parent.width - 28; height: 32; radius: 16; color: "#2a2e36"; clip: true
            Rectangle { width: parent.width * media.vol / 100; height: parent.height; radius: 16; color: "#1f3f6e" }
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Volume"; color: "#cfe0ff"; font.pixelSize: 13 }
            Text { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: Math.round(media.vol) + "%"; color: "#cfe0ff"; font.pixelSize: 13 }
            MouseArea {
                anchors.fill: parent; preventStealing: true
                onPressed: media.dragVol = Math.max(0, Math.min(100, Math.round(mouse.x / width * 100)))
                onPositionChanged: media.dragVol = Math.max(0, Math.min(100, Math.round(mouse.x / width * 100)))
                onReleased: { root.setVolume(media.dragVol); media.dragVol = -1 }
                onCanceled: media.dragVol = -1
            }
        }
    }

    // ----- Lights -----
    Item {
        id: header
        anchors.top: media.bottom; width: parent.width; height: 48
        Text { x: 18; anchors.verticalCenter: parent.verticalCenter; text: "Lights"; color: "white"; font.pixelSize: 20; font.bold: true }
        Text {
            x: 90; anchors.verticalCenter: parent.verticalCenter
            text: root.onCount() + " of " + Cfg.lights.length + " on"; color: "#9aa0aa"; font.pixelSize: 13
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: 84; height: 30; radius: 15; color: "#2a2e36"
            Text { anchors.centerIn: parent; text: "All off"; color: "white"; font.pixelSize: 13 }
            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: root.allOff() }
        }
    }

    Grid {
        id: grid
        anchors.top: header.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        columns: 2; spacing: 10
        Repeater {
            model: Cfg.lights.length
            delegate: Rectangle {
                id: tile
                readonly property var ent: Cfg.lights[index].entity
                readonly property var inf: root.info(ent)
                readonly property bool isOn: inf.s === "on"
                readonly property bool dimmable: root.ids(ent)[0].indexOf("light.") === 0
                property real dragPct: -1
                readonly property real pct: dragPct >= 0 ? dragPct : (isOn ? (inf.b > 0 ? inf.b / 2.55 : 100) : 0)
                width: (root.width - 34) / 2; height: 70; radius: 14
                color: inf.s === "unavailable" ? "#16181d" : "#1c1f26"
                border.color: isOn ? "#3d7bd9" : "#2a2e36"; border.width: 1
                clip: true
                Rectangle { width: parent.width * tile.pct / 100; height: parent.height; radius: 14; color: "#1f3f6e"; visible: tile.pct > 0 }
                Text {
                    x: 12; y: 10; width: parent.width - 24
                    text: Cfg.lights[index].name; color: "white"; font.pixelSize: 14; elide: Text.ElideRight
                }
                Text {
                    x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                    text: tile.inf.s === "unavailable" ? "—" : (tile.isOn || tile.dragPct > 0 ? Math.round(tile.pct) + "%" : "Off")
                    color: tile.isOn ? "#cfe0ff" : "#7a808a"; font.pixelSize: 12
                }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                    width: 34; height: 18; radius: 9
                    color: tile.isOn ? "#3d7bd9" : "#3a3f48"
                    Rectangle { width: 14; height: 14; radius: 7; y: 2; x: tile.isOn ? 18 : 2; color: "white" }
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    property real startX: 0
                    property bool dragging: false
                    onPressed: { startX = mouse.x; dragging = false }
                    onPositionChanged: {
                        if (!tile.dimmable) return
                        if (!dragging && Math.abs(mouse.x - startX) > 12) dragging = true
                        if (dragging) tile.dragPct = Math.max(0, Math.min(100, Math.round(mouse.x / width * 100)))
                    }
                    onReleased: {
                        if (dragging) root.setBrightness(tile.ent, tile.dragPct)
                        else root.toggle(tile.ent)
                        tile.dragPct = -1
                    }
                    onCanceled: tile.dragPct = -1
                }
            }
        }
    }

    // ----- room picker -----
    Rectangle {
        id: picker
        visible: false
        anchors.fill: parent; color: "#e6000000"
        MouseArea { anchors.fill: parent; onClicked: picker.visible = false }
        Rectangle {
            x: 24; y: 60; width: parent.width - 48; height: parent.height - 120; radius: 16; color: "#1c1f26"
            ListView {
                anchors.fill: parent; anchors.margins: 8; clip: true
                model: Cfg.media.length
                delegate: Rectangle {
                    readonly property string e: Cfg.media[index].entity
                    readonly property string s: root.stateOf(e)
                    width: ListView.view.width; height: 48; radius: 10
                    color: e === root.mediaEnt ? "#1f3f6e" : "transparent"
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: Cfg.media[index].name; color: "white"; font.pixelSize: 15 }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                        text: s === "playing" ? "Playing" : (s === "paused" ? "Paused" : ""); color: "#8fb4ff"; font.pixelSize: 12
                    }
                    MouseArea { anchors.fill: parent; onClicked: { root.mediaEnt = parent.e; root.mediaPicked = true; picker.visible = false } }
                }
            }
        }
    }

    // Full HA web view, on demand. Unloaded when you leave it, to free memory and CPU.
    Loader {
        id: web
        anchors.fill: parent
        active: false
        source: "HaWeb.qml"
        onLoaded: item.backRequested.connect(function() { web.active = false })
    }
}
