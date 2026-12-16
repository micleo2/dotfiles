pragma ComponentBehavior: Bound
import "../.."
import "../../services"
import "../../ui" as Ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// What is open on this bar's monitor, one cell per place to go. An app is
// one cell however many windows it has, with a mark for each under it. A
// split (two windows on a split-<n> workspace, see hypr/beside.lua) is one
// cell with both icons, set like a fraction, and its windows no longer count
// towards their apps' own cells.
//
// An app without a letter of its own has its number beside the icon: the key
// that goes to it (the guests in hypr/beside.lua).
//
// A click goes to the place's last focused window, or on to its next one
// when it already has focus.
Ui.Chip {
    id: root

    required property var barScreen

    readonly property var windows: Hyprland.toplevels.values.filter(w => {
        return root.appId(w) !== "" && w.monitor !== null && w.monitor.name === root.barScreen.name;
    })
    // Place names, in the order their apps were opened (AppOrder). A split
    // goes by the earlier of its two apps, after that app's own cell; which
    // side each is on does not matter, so swapping them moves nothing.
    readonly property var places: {
        const ranks = {};
        for (const w of root.windows) {
            const place = root.placeOf(w);
            const rank = AppOrder.rank(root.appId(w)) + (place.startsWith("split:") ? 0.5 : 0);
            ranks[place] = Math.min(ranks[place] ?? rank, rank);
        }
        return Object.keys(ranks).sort((a, b) => ranks[a] - ranks[b] || (a < b ? -1 : 1));
    }
    readonly property bool available: root.places.length > 0

    // Place -> address of its last focused window.
    property var lastFocused: ({})

    visible: root.available
    padding: 0

    function appId(w) {
        return w.wayland ? String(w.wayland.appId) : "";
    }

    function inSplit(w) {
        return w.workspace !== null && /^split-\d+$/.test(w.workspace.name);
    }

    // Strings, so a cell survives its windows changing.
    function placeOf(w) {
        return root.inSplit(w) ? "split:" + w.workspace.name : "app:" + root.appId(w);
    }

    // A split's windows come left one first. Positions are only as fresh as
    // the last refreshToplevels (see `details`).
    function windowsIn(place) {
        const own = root.windows.filter(w => root.placeOf(w) === place);
        if (!place.startsWith("split:"))
            return own;
        const x = w => w.lastIpcObject && w.lastIpcObject.at ? w.lastIpcObject.at[0] : 0;
        return own.sort((a, b) => x(a) - x(b));
    }

    // The guest numbers on these windows, "" when there are none.
    function numbersOf(windows) {
        const found = new Set();
        for (const w of windows) {
            for (const tag of w.lastIpcObject?.tags ?? []) {
                const number = String(tag).match(/^guest-(\d)\*?$/);
                if (number)
                    found.add(number[1]);
            }
        }
        return Array.from(found).join(" ");
    }

    function activate(place) {
        const own = root.windowsIn(place);
        if (own.length === 0)
            return;
        const current = own.findIndex(w => w.wayland.activated);
        const last = own.findIndex(w => w.address === root.lastFocused[place]);
        const next = current >= 0 ? (current + 1) % own.length : Math.max(0, last);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${own[next].address}" })`);
    }

    // To the cell `by` places along, stopping at either end.
    function step(by) {
        const at = root.places.findIndex(place => root.windowsIn(place).some(w => w.wayland.activated));
        const to = at < 0 ? (by > 0 ? 0 : root.places.length - 1) : at + by;
        if (to >= 0 && to < root.places.length)
            root.activate(root.places[to]);
    }

    function remember() {
        const w = Hyprland.activeToplevel;
        if (w && root.appId(w) !== "")
            root.lastFocused[root.placeOf(w)] = w.address;
    }

    Component.onCompleted: root.remember()

    // The three-finger swipe (hypr/hyprland.lua). One bar per monitor, each
    // with its own apps.
    IpcHandler {
        target: "apps-" + root.barScreen.name

        function next(): void {
            root.step(1);
        }

        function previous(): void {
            root.step(-1);
        }
    }

    Connections {
        target: Hyprland

        function onActiveToplevelChanged() {
            root.remember();
        }

        function onRawEvent(event) {
            if (event.name === "movewindowv2" || event.name === "openwindow")
                details.restart();
        }
    }

    // Positions and tags are not pushed. Windows are moved into a split one by
    // one and may then swap sides, and a new one is numbered after it opens.
    Timer {
        id: details

        interval: 60
        running: true
        onTriggered: Hyprland.refreshToplevels()
    }

    RowLayout {
        height: root.height
        spacing: 0

        Repeater {
            model: ScriptModel {
                values: root.places
            }

            Rectangle {
                id: cell

                required property string modelData
                required property int index

                readonly property var own: root.windowsIn(cell.modelData)
                readonly property bool split: cell.modelData.startsWith("split:") && cell.own.length > 1
                readonly property bool counted: !cell.split && cell.own.length > 1
                readonly property string number: root.numbersOf(cell.own)
                readonly property bool focused: cell.own.some(w => w.wayland.activated)
                readonly property bool urgent: cell.own.some(w => w.urgent)
                // The divider takes the left two pixels of every cell but the first.
                readonly property int inset: cell.index > 0 ? 2 : 0
                readonly property int iconSize: Config.settings.bar.trayIconSize

                implicitWidth: (cell.split ? cell.iconSize * 2 + cell.inset : 28) + numberSpace.width
                Layout.fillHeight: true
                color: cell.urgent ? Config.colors.urgent : (cell.focused || mouse.containsMouse ? Config.colors.shadow : Config.colors.base)

                Rectangle {
                    visible: cell.index > 0
                    width: 2
                    height: parent.height
                    color: Config.colors.outline
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: cell.inset
                    anchors.rightMargin: numberSpace.width

                    AppIcon {
                        visible: !cell.split
                        anchors.horizontalCenter: parent.horizontalCenter
                        // Up, to make room for the marks.
                        y: cell.counted ? 1 : Math.round((parent.height - height) / 2)
                        app: cell.own.length > 0 ? root.appId(cell.own[0]) : ""
                        size: cell.iconSize
                    }

                    // A mark per window, once there is more than the one the
                    // icon already says. Past four they run together into a
                    // line: more than can be told at a glance.
                    Row {
                        visible: cell.counted
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - 4
                        spacing: 2

                        Repeater {
                            model: cell.own.length > 4 ? 1 : cell.own.length

                            Rectangle {
                                width: cell.own.length > 4 ? cell.iconSize : 3
                                height: 3
                                color: Config.colors.text
                            }
                        }
                    }

                    // The left window over the right one, across a slash.
                    Loader {
                        anchors.fill: parent
                        active: cell.split

                        sourceComponent: Item {
                            id: fraction

                            readonly property int small: Math.round(cell.iconSize * 0.78)

                            AppIcon {
                                x: 2
                                y: 1
                                app: root.appId(cell.own[0])
                                size: fraction.small
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 2
                                height: fraction.height * 1.12
                                rotation: 27
                                antialiasing: true
                                color: Config.colors.outline
                            }

                            AppIcon {
                                x: fraction.width - width - 2
                                y: fraction.height - height - 1
                                app: cell.own.length > 1 ? root.appId(cell.own[1]) : ""
                                size: fraction.small
                            }
                        }
                    }
                }

                Item {
                    id: numberSpace

                    anchors.right: parent.right
                    width: cell.number === "" ? 0 : Math.round(numberLabel.implicitWidth) + 1
                    height: parent.height

                    Ui.Label {
                        id: numberLabel

                        anchors.verticalCenter: parent.verticalCenter
                        x: -2
                        text: cell.number
                    }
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
