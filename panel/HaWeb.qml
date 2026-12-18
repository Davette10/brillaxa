// Brillaxa: full Home Assistant web view, opened from the native page (HaView.qml).
// Freezes itself while hidden.
import QtQuick 2.9
import QtWebEngine 1.10
import "config.js" as Cfg

Rectangle {
    id: root
    signal backRequested()
    color: "black"

    // Freeze the page while hidden (screen asleep or picture frame showing),
    // so it costs no CPU; thaw instantly on wake with no reload.
    onVisibleChanged: haView.lifecycleState = visible ? WebEngineView.LifecycleState.Active
                                                      : WebEngineView.LifecycleState.Frozen

    WebEngineView {
        id: haView
        anchors.fill: parent
        anchors.topMargin: 44
        url: Cfg.haUrl + Cfg.dashboardPath
        backgroundColor: "black"
        profile: WebEngineProfile {
            storageName: "ha"
            persistentStoragePath: "/var/lib/ha-panel/profile"
            cachePath: "/var/lib/ha-panel/profile/cache"
            httpCacheType: WebEngineProfile.DiskHttpCache
        }
        // Renderer killed (e.g. low memory): reload instead of staying blank.
        onRenderProcessTerminated: reloadTimer.start()
        Timer { id: reloadTimer; interval: 3000; onTriggered: haView.reload() }
    }

    Rectangle {
        width: parent.width; height: 44
        color: "#202020"
        Text {
            x: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "< Lights"
            color: "white"
            font.pixelSize: 16
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            text: "Reload"
            color: "#bbbbbb"
            font.pixelSize: 14
            MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: haView.reload() }
        }
        MouseArea {
            width: parent.width / 2; height: parent.height
            onClicked: root.backRequested()
        }
    }
}
