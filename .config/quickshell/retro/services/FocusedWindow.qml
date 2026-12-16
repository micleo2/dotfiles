pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property string application_name: {
        const levels = Hyprland.toplevels.values;
        for (let i = 0; i < levels.length; i++) {
            const level = levels[i].wayland;
            if (level === null || level === undefined)
                continue;

            if (level.activated)
                return String(level.appId);
        }
        return "";
    }

    readonly property bool should_show: root.application_name !== ""
    // A Steam game's class is only an id; its title is the name.
    readonly property string application_display_name: root.application_name.startsWith("steam_app_") ? (Hyprland.activeToplevel?.title ?? "") : AppInfo.name(root.application_name)
}
