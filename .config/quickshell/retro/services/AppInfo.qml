pragma Singleton
import QtQuick
import Quickshell

// A window class resolved to its application: desktop entry, icon, name.
Singleton {
    id: root

    // chromium --app windows carry the forced chrome-<host>__<path>-<profile>
    // class, and webapp launchers record it as StartupWMClass, so
    // heuristicLookup() (exact id, then StartupWMClass) maps the window back
    // to its entry's name + icon.
    function entry(appId) {
        // Entries load after the shell starts; reading the list makes a
        // binding that calls this look again once they are in.
        if (appId === "" || DesktopEntries.applications.values.length === 0)
            return null;
        return DesktopEntries.heuristicLookup(appId);
    }

    // "" when no icon is found.
    function icon(appId) {
        if (appId === "")
            return "";

        const found = root.entry(appId);
        if (found !== null && found !== undefined && found.icon !== "") {
            const icon = String(found.icon);
            if (icon.startsWith("/"))
                return icon;
            const entryPath = Quickshell.iconPath(icon, true);
            if (entryPath !== "")
                return entryPath;
        }

        const path = Quickshell.iconPath(appId, true);
        if (path !== "")
            return path;

        // Steam installs an icon per game, under the same id as the class.
        const game = appId.match(/^steam_app_(\d+)$/);
        if (game !== null)
            return Quickshell.iconPath("steam_icon_" + game[1], true);

        // Reverse-DNS app-ids usually ship their icon under the last dot segment.
        return Quickshell.iconPath(root.shortName(appId), true);
    }

    function name(appId) {
        if (appId === "")
            return "";

        const found = root.entry(appId);
        if (found !== null && found !== undefined && found.name !== "")
            return String(found.name);

        return root.shortName(appId);
    }

    function shortName(appId) {
        const segments = appId.split('.');
        return segments[segments.length - 1].toLocaleLowerCase();
    }
}
