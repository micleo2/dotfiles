pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Notifications
import "../lcd" as Lcd
import "../ui" as Ui
import ".."
import "../lcd/text.js" as TextUtil
import "glyphs.js" as Glyphs

// One notification as a Game & Watch style LCD module, in the OSD's frame:
// hard offset shadow, outlined bezel, dark face. Inside, a pictogram for
// what kind of thing arrived, a character grid with the app and time on the
// top row, the summary on the second (scrolling if it does not fit) and up
// to two rows of body, and a bar of LCD segments, one per second of life,
// draining as the toast's life runs out. Critical toasts light in the urgent colour, blink their
// pictogram, and have no bar because they never expire.
//
// Every toast is the same width whatever it says. That is what makes it read
// as a module and not a card.
Item {
    id: root

    required property var notification
    property int columns: 28
    property int bodyRows: 2

    // What the rules made of the notification; the raw object is only used
    // for identity and for click handling.
    readonly property var view: Notifications.viewOf(root.notification)

    readonly property bool critical: root.view.urgency === NotificationUrgency.Critical
    // The unlit grid stays neutral; only the ink goes urgent.
    readonly property color ink: root.critical ? Config.colors.urgent : Config.colors.text

    readonly property string time: Qt.formatTime(new Date(Notifications.arrivedAt(root.notification)), "HH:mm")
    readonly property string appLabel: TextUtil.fit(TextUtil.appLabel(root.view.appName, root.view.desktopEntry), root.columns - root.time.length - 1)
    readonly property string summary: root.view.summary
    // With no summary the body moves up and gains its row.
    readonly property bool hasSummary: root.summary !== ""
    readonly property int bodyRow: root.hasSummary ? 2 : 1
    readonly property var body: TextUtil.wrap(root.view.body, root.columns, root.bodyRows + (root.hasSummary ? 0 : 1))
    readonly property string code: String(root.view.code || "")
    readonly property int codeRow: root.bodyRow + root.body.length
    readonly property var pictogram: Glyphs.pick(root.view.kind, root.view.appName, root.view.desktopEntry, root.summary, root.view.urgency, NotificationUrgency.Critical)

    readonly property bool expires: Notifications.expires(root.notification)
    readonly property real remaining: Notifications.remaining(root.notification)
    // One bar segment per second of life, so the bar drains at a readable
    // one-per-second.
    readonly property int seconds: Math.max(1, Math.round(Notifications.duration(root.notification) / 1000))
    readonly property bool hovered: hover.hovered

    onHoveredChanged: Notifications.setPaused(root.notification, root.hovered)

    // A critical toast blinks its pictogram, the way an LCD flags an alarm.
    property bool blinkOn: true

    Timer {
        running: root.critical
        interval: 500
        repeat: true
        onTriggered: root.blinkOn = !root.blinkOn
    }

    implicitWidth: bezel.width + bezel.shadowOffset
    implicitHeight: bezel.height + bezel.shadowOffset

    Lcd.Bezel {
        id: bezel

        Row {
            spacing: 16

            Lcd.PixelGlyph {
                anchors.verticalCenter: parent.verticalCenter
                rows: root.pictogram
                cell: 5
                color: root.ink
                opacity: root.critical && !root.blinkOn ? 0.35 : 1
            }

            Column {
                spacing: 6

                Lcd.CharGrid {
                    id: grid

                    columns: root.columns
                    rows: root.codeRow + (root.code !== "" ? 1 : 0)

                    // Row 0: who, and when.
                    Lcd.CellText {
                        grid: grid
                        text: root.appLabel
                        color: root.ink
                    }

                    Lcd.CellText {
                        grid: grid
                        align: Text.AlignRight
                        text: root.time
                        color: root.ink
                    }

                    // Row 1: the summary, crawling if it overflows.
                    Item {
                        visible: root.hasSummary
                        x: 0
                        y: grid.rowY(1)
                        width: grid.width
                        height: grid.cellHeight

                        Ui.MarqueeLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            maxWidth: grid.width
                            text: root.summary
                            color: root.ink
                            size: grid.size
                            letterSpacing: grid.letterSpacing
                        }
                    }

                    // The rows after the summary: the body.
                    Repeater {
                        model: root.body

                        Lcd.CellText {
                            required property string modelData
                            required property int index

                            grid: grid
                            row: root.bodyRow + index
                            text: modelData
                            color: root.ink
                        }
                    }

                    Lcd.CellText {
                        visible: root.code !== ""
                        grid: grid
                        row: root.codeRow
                        align: Text.AlignRight
                        text: "[COPY " + root.code + "]"
                        color: root.ink
                    }
                }

                Lcd.LcdBars {
                    visible: root.expires
                    totalWidth: grid.width
                    segments: root.seconds
                    segmentHeight: 6
                    spacing: 3
                    filled: Math.ceil(root.remaining * segments)
                    color: root.ink
                }
            }
        }
    }

    HoverHandler {
        id: hover

        parent: bezel
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    MouseArea {
        id: clicks

        parent: bezel
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton && root.code !== "" && grid.mapFromItem(clicks, mouse.x, mouse.y).y >= grid.rowY(root.codeRow))
                Notifications.copyCode(root.notification);
            else if (mouse.button === Qt.LeftButton)
                Notifications.invoke(root.notification);
            else if (mouse.button === Qt.MiddleButton)
                Notifications.block(root.notification);
            else
                root.notification.dismiss();
        }
    }
}
