pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// The running apps in the order they were opened, for the bar to lay icons
// out in. An app joins at the end and keeps its place until its last window
// closes, on whichever monitor, so neither focus nor closing its oldest window
// moves it.
Singleton {
    id: root

    readonly property alias apps: kept.apps

    // An app not listed yet goes last, where it is about to be added.
    function rank(appId) {
        const at = kept.apps.indexOf(appId);
        return at < 0 ? kept.apps.length : at;
    }

    function sync() {
        const open = Hyprland.toplevels.values;
        const age = {};
        let unresolved = open.length === 0;
        for (const w of open) {
            const app = w.wayland ? String(w.wayland.appId) : "";
            if (app === "") {
                unresolved = true;
                continue;
            }
            // Hyprland numbers windows as they open.
            const id = w.lastIpcObject ? parseInt(w.lastIpcObject.stableId, 16) : NaN;
            age[app] = Math.min(age[app] ?? Number.MAX_VALUE, isNaN(id) ? Number.MAX_VALUE : id);
        }
        // A window whose app is not known yet would look like one that closed.
        const stay = kept.apps.filter(app => unresolved || app in age);
        const added = Object.keys(age).filter(app => !stay.includes(app)).sort((a, b) => age[a] - age[b]);
        const next = stay.concat(added);
        if (next.join("\n") !== kept.apps.join("\n"))
            kept.apps = next;
    }

    // Every window, with what decides its app, so that any change syncs.
    readonly property string signature: Hyprland.toplevels.values.map(w => w.address + (w.wayland ? w.wayland.appId : "")).join("\n")

    onSignatureChanged: settle.restart()

    PersistentProperties {
        id: kept

        reloadableId: "appOrder"

        property var apps: []

        onLoaded: settle.restart()
        onReloaded: settle.restart()
    }

    // Long enough for a shell start to have heard about every window.
    Timer {
        id: settle

        interval: 150
        onTriggered: root.sync()
    }
}
