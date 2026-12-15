import QtQuick
import Quickshell.Widgets
import "../../services"
import "../../ui" as Ui

// An app's icon, found by its window class, or a plain window when it has
// none.
Item {
    id: root

    property string app: ""
    property int size: 18

    width: root.size
    height: root.size

    IconImage {
        id: image

        anchors.fill: parent
        source: AppInfo.icon(root.app)
        visible: image.status === Image.Ready
    }

    Ui.Glyph {
        anchors.centerIn: parent
        visible: image.source.toString() === "" || image.status === Image.Error
        text: "web_asset"
        size: root.size
    }
}
