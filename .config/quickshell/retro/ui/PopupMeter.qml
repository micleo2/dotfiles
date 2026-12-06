import QtQuick
import ".."
import "../lcd" as Lcd

// A readout line under a popup row: a short name, LCD level bars, the
// percentage and a trailing note.
Item {
    id: root

    property string label: ""
    // 0-100, or negative when unknown.
    property real percent: -1
    property string detail: ""
    property bool dim: false
    property int segments: 10

    readonly property int size: Math.round(Config.settings.bar.fontSize * 0.8)

    implicitWidth: parent ? parent.width : 0
    implicitHeight: Math.max(20, name.implicitHeight + 2)

    Label {
        id: name

        anchors.left: parent.left
        anchors.leftMargin: 30
        anchors.verticalCenter: parent.verticalCenter
        width: root.size * 3
        elide: Text.ElideRight
        size: root.size
        text: root.label
    }

    Lcd.LcdBars {
        anchors.left: name.right
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        opacity: root.dim ? 0.45 : 1
        totalWidth: Math.max(20, amount.x - x - 8)
        segments: root.segments
        segmentHeight: 12
        filled: root.percent > 0 ? Math.max(1, Math.round(root.percent * root.segments / 100)) : 0
    }

    Label {
        id: amount

        anchors.right: note.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: root.size * 2
        horizontalAlignment: Text.AlignRight
        size: root.size
        opacity: root.dim ? 0.45 : 1
        text: root.percent < 0 ? "--" : Math.round(root.percent) + "%"
    }

    Label {
        id: note

        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: root.size * 4
        horizontalAlignment: Text.AlignRight
        size: root.size
        opacity: 0.75
        text: root.detail
    }
}
