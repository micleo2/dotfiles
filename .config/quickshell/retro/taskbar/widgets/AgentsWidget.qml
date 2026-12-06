pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../ui" as Ui
import "../../services"

Ui.Chip {
    id: root

    required property var barScreen
    required property bool primary

    readonly property bool available: Modules.allow("agents", Agents.ready)

    visible: root.available
    interactive: true
    fillColor: Agents.over ? Config.colors.urgent : Config.colors.shadow

    // No scroll-to-switch: a switch moves the login under running sessions,
    // too much for a stray wheel tick.
    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton)
            Agents.check();
        else
            popup.toggle();
    }

    Ui.Glyph {
        anchors.verticalCenter: parent.verticalCenter
        slot: Config.settings.bar.iconSlot
        text: "asterisk"
    }

    Ui.Label {
        anchors.verticalCenter: parent.verticalCenter
        text: {
            var a = Agents.active;
            if (a === null)
                return "";
            var mark = Agents.accounts.length > 1 ? a.label.charAt(0).toUpperCase() + " " : "";
            return mark + (a.peak < 0 ? "--" : a.peak + "%");
        }
    }

    Ui.Popup {
        id: popup

        anchorItem: root
        barScreen: root.barScreen
        cardWidth: 340

        onOpenedChanged: {
            if (popup.opened)
                Agents.refresh();
        }

        Ui.SectionLabel {
            text: "Claude"
        }

        Repeater {
            model: Agents.accounts

            Column {
                id: account

                required property var modelData

                width: parent ? parent.width : 0
                spacing: 2

                Ui.PopupRow {
                    rowKey: "account:" + account.modelData.id

                    glyph: "person"
                    text: account.modelData.label
                    detail: {
                        var a = account.modelData;
                        if (a.needsSignIn)
                            return "sign in";
                        return a.plan + (a.stale && a.age !== "" ? "  " + a.age + " old" : "");
                    }
                    selected: account.modelData.active
                    busy: Agents.switching === account.modelData.id
                    onClicked: {
                        var a = account.modelData;
                        if (a.needsSignIn) {
                            popup.close();
                            Agents.relogin(a.id);
                        } else if (!a.active) {
                            Agents.use(a.id);
                        }
                    }
                }

                Repeater {
                    model: account.modelData.limits

                    Ui.PopupMeter {
                        required property var modelData

                        label: modelData.label
                        percent: modelData.percent
                        detail: modelData.resets
                        dim: account.modelData.stale
                    }
                }
            }
        }

        Ui.SectionLabel {
            text: "Accounts"
        }

        Ui.PopupRow {
            rowKey: "add"

            glyph: "add"
            text: "Add account…"
            onClicked: {
                popup.close();
                Agents.add();
            }
        }

        Ui.PopupRow {
            rowKey: "check"

            glyph: "refresh"
            text: "Check now"
            detail: Agents.checkedAt > 0 ? Agents.span(Agents.now - Agents.checkedAt) + " ago" : ""
            busy: Agents.checking
            onClicked: Agents.check()
        }
    }

    Ui.PopupIpc {
        target: "agents"
        enabled: root.primary
    }
}
