pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../notifications"

// Subscription accounts for coding agents and their limits, as
// services/agents/agent-accounts keeps them. That script is the only thing
// that touches logins; this reads the usage record it writes.
Singleton {
    id: root

    readonly property bool enabled: Modules.on("agents")
    readonly property string script: Quickshell.shellDir + "/services/agents/agent-accounts"
    readonly property string recordPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/agent-accounts/usage/claude.json"

    property var record: null
    property string recordText: ""
    property double now: Date.now()
    property double alertedAt: 0
    property string switching: ""
    readonly property bool checking: poller.running || forced.running

    readonly property int threshold: root.record && root.record.threshold ? root.record.threshold : 95
    readonly property double checkedAt: root.record && root.record.checkedAt ? root.record.checkedAt : 0

    // Each account with its limits as they read now: a window whose reset
    // has passed is empty, whatever was last measured.
    readonly property var accounts: {
        var out = [];
        var list = root.record && root.record.accounts ? root.record.accounts : [];
        for (var i = 0; i < list.length; i++) {
            var a = list[i];
            var limits = [];
            var peak = -1;
            for (var j = 0; j < (a.limits || []).length; j++) {
                var l = a.limits[j];
                var open = !(l.resetsAtMs > 0) || l.resetsAtMs > root.now;
                var percent = open ? Math.round(l.percent * 100) : 0;
                // As Omarchy's bar icon: a model's own allowance (Fable
                // Weekly) stops only that model, so it never decides.
                if (l.scoped !== true)
                    peak = Math.max(peak, percent);
                limits.push({
                    label: l.short || l.label,
                    percent: percent,
                    resets: open && l.resetsAtMs > 0 ? root.span(l.resetsAtMs - root.now) : ""
                });
            }
            out.push({
                id: a.id,
                label: a.label,
                plan: a.plan,
                active: a.active === true,
                signedIn: a.signedIn === true,
                needsSignIn: a.signedIn !== true || a.usageStatusText === "Sign-in expired",
                stale: a.stale === true,
                age: a.fetchedAt > 0 ? root.span(root.now - a.fetchedAt) : "",
                limits: limits,
                peak: peak
            });
        }
        return out;
    }

    readonly property var active: {
        for (var i = 0; i < root.accounts.length; i++) {
            if (root.accounts[i].active)
                return root.accounts[i];
        }
        return root.accounts.length > 0 ? root.accounts[0] : null;
    }
    readonly property bool ready: root.active !== null && root.active.signedIn
    readonly property bool over: root.active !== null && root.active.peak >= 90

    function span(ms) {
        var minutes = Math.max(1, Math.floor(ms / 60000));
        var hours = Math.floor(minutes / 60);
        var days = Math.floor(hours / 24);
        if (days > 0)
            return days + "d " + (hours % 24) + "h";
        if (hours > 0)
            return hours + "h " + (minutes % 60) + "m";
        return minutes + "m";
    }

    function ingest(text) {
        if (text === "" || text === root.recordText)
            return;
        var parsed;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
            return;
        }
        root.recordText = text;
        root.record = parsed;
        root.now = Date.now();
        root.announce(parsed.alert);
    }

    function announce(alert) {
        if (!alert || !(alert.at > root.alertedAt))
            return;
        root.alertedAt = alert.at;
        // An alert already in the record when the shell starts was shown by
        // the instance before this one.
        if (Date.now() - alert.at > 60000)
            return;
        var target = String(alert.target || "");
        Notifications.post({
            appName: "Claude",
            desktopEntry: "agent-accounts",
            summary: String(alert.title || ""),
            body: String(alert.body || ""),
            urgency: 2,
            actions: [{
                    identifier: "default",
                    invoke: function () {
                        if (target !== "")
                            root.use(target);
                    }
                }]
        });
    }

    function refresh() {
        poller.run();
    }

    function check() {
        forced.run();
    }

    function use(id) {
        if (switcher.running)
            return;
        root.switching = id;
        switcher.command = [root.script, "use", id];
        switcher.running = true;
    }

    function terminal(args) {
        Quickshell.execDetached(["kitty", "--class", "agent-accounts", "--title", "Claude accounts", root.script].concat(args).concat(["--pause"]));
    }

    function add() {
        root.terminal(["add"]);
    }

    function relogin(id) {
        root.terminal(["relogin", id]);
    }

    // Every 15 minutes, every three once the account in use is within 15
    // points of the threshold.
    Command {
        id: poller

        command: [root.script, "refresh"]
        polling: root.enabled
        interval: root.active !== null && root.active.peak >= root.threshold - 15 ? 180000 : 900000
        onCollected: (text) => {
            root.ingest(text.trim());
            view.reload();
        }
    }

    Command {
        id: forced

        command: [root.script, "refresh", "--force"]
        onCollected: (text) => root.ingest(text.trim())
    }

    Process {
        id: switcher

        onExited: { // qmllint disable signal-handler-parameters
            root.switching = "";
            poller.run();
        }
    }

    // Picks up a change made from a terminal, and a switch before its limits
    // check lands.
    FileView {
        id: view

        path: root.enabled ? root.recordPath : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.ingest(text().trim())
    }

    Timer {
        running: root.enabled && root.record !== null
        interval: 60000
        repeat: true
        onTriggered: root.now = Date.now()
    }
}
