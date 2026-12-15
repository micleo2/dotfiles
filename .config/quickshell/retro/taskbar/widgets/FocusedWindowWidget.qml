import "../.."
import "../../ui" as Ui
import QtQuick
import "../../services"

// The focused window's name; its icon is already in AppsWidget. Hidden,
// frame and all, when there is nothing to show.
Ui.Chip {
    id: root

    readonly property bool available: FocusedWindow.should_show

    visible: root.available

    Ui.MarqueeLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: FocusedWindow.application_display_name
        // Beyond this the name scrolls in place instead of widening the bar.
        maxWidth: 220
    }

}
