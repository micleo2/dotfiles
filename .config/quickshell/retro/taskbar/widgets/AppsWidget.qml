pragma ComponentBehavior: Bound
import "../.."
import "../../services"
import "../../ui" as Ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

// One icon per running app on this bar's monitor, however many windows it
// has: the app-focus counterpart of WorkspacesWidget, drawn the same way. A
// click goes to the app's last focused window, or on to its next one when
// the app already has focus.
Ui.Chip {
    id: root

    required property var barScreen

    readonly property var windows: Hyprland.toplevels.values.filter(w => {
        return root.appId(w) !== "" && w.monitor !== null && w.monitor.name === root.barScreen.name;
    })
    // App ids in the order their first window opened.
    readonly property var apps: Array.from(new Set(root.windows.map(w => root.appId(w))))
    readonly property bool available: root.apps.length > 0

    // App id -> address of its last focused window.
    property var lastFocused: ({})

    visible: root.available
    padding: 0

    function appId(w) {
        return w.wayland ? String(w.wayland.appId) : "";
    }

    function activate(id) {
        const own = root.windows.filter(w => root.appId(w) === id);
        if (own.length === 0)
            return;
        const current = own.findIndex(w => w.wayland.activated);
        const last = own.findIndex(w => w.address === root.lastFocused[id]);
        const next = current >= 0 ? (current + 1) % own.length : Math.max(0, last);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${own[next].address}" })`);
    }

    function remember() {
        const w = Hyprland.activeToplevel;
        if (w && root.appId(w) !== "")
            root.lastFocused[root.appId(w)] = w.address;
    }

    Component.onCompleted: root.remember()

    Connections {
        target: Hyprland

        function onActiveToplevelChanged() {
            root.remember();
        }
    }

    RowLayout {
        height: root.height
        spacing: 0

        Repeater {
            model: ScriptModel {
                values: root.apps
            }

            Rectangle {
                id: cell

                required property string modelData
                required property int index

                readonly property bool focused: cell.modelData === FocusedWindow.application_name
                readonly property bool urgent: root.windows.some(w => w.urgent && root.appId(w) === cell.modelData)

                implicitWidth: 28
                Layout.fillHeight: true
                color: cell.urgent ? Config.colors.urgent : (cell.focused || mouse.containsMouse ? Config.colors.shadow : Config.colors.base)

                Rectangle {
                    visible: cell.index > 0
                    width: 2
                    height: parent.height
                    color: Config.colors.outline
                }

                IconImage {
                    id: icon

                    // Centred in what the divider leaves of the cell.
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: cell.index > 0 ? 1 : 0
                    implicitSize: Config.settings.bar.trayIconSize
                    source: AppInfo.icon(cell.modelData)
                    visible: icon.status === Image.Ready
                }

                // No icon for this app: a plain window.
                Ui.Glyph {
                    anchors.centerIn: icon
                    visible: icon.source.toString() === "" || icon.status === Image.Error
                    text: "web_asset"
                    size: Config.settings.bar.trayIconSize
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activate(cell.modelData)
                }
            }
        }
    }
}
