.pragma library

// The notification pre-processor. Every notification is turned into a plain
// "view" and pushed through RULES, in order, before anything else looks at
// it. The toast, the history and the lifetime all read the view and never
// the raw notification, so a rule here rewrites what is shown, how long it
// stays and whether it appears at all.
//
// A view starts as a copy of the notification, text already stripped of
// markup and whitespace-collapsed (newlines kept):
//
//   appName, desktopEntry, summary, body, urgency, expireTimeout, transient
//
// Besides rewriting those, a rule may set:
//
//   kind       "chat" | "power" | "shell" | "alert" | "bell": the pictogram,
//              instead of guessing it from the app name.
//   duration   Milliseconds on screen, in place of the urgency default.
//   drop       true: never shown, never recorded.
//   silent     true: no toast; straight to history, like do-not-disturb.
//   bypassDnd  true: shown even under do-not-disturb.
//   appId      The window app id to focus on click, when the sender's name
//              is not it (a PWA, say).
//   code       A one-time code found in the text; the toast offers to copy it.
//
// Anything else a rule sets (`origin` below) is scratch for later rules.
//
// A rule is { name, match, apply }. `match` is a function of the view, or
// an object whose every field must hold against the view: a RegExp is
// tested (no /g flag: test() would remember its position), a string is
// compared case-insensitively, anything else with ===. `apply` is a
// function of the view, or an object of fields to set. Every matching rule
// runs, in order, until one sets `drop` or carries `stop: true`.
//
// After the rules comes the user's blocklist, which is data rather than
// code: entries live in settings.json and are handed to process() by
// Notifications. An entry is { app, text }, either side optional; `app` is
// matched against the app name and the desktop entry, `text` against the
// summary and body together. A plain string matches anywhere in the field,
// case-insensitively; text between slashes, /like this/, is a regular
// expression. A match drops the notification. Blocks run last so a pattern
// matches what the toast would have said, not the sender's raw fields.

var LOW = 0;
var NORMAL = 1;
var CRITICAL = 2;

var RULES = [
    // Chromium web notifications: the summary is the site's own title, and
    // the body opens with the tab's origin and a blank line. Pull the origin
    // out for the rules below, name the header after the site, and clear a
    // summary that just repeats the site name so the message moves up.
    {
        name: "chromium web app",
        match: {
            appName: /^(chromium|google-chrome|chrome|brave|vivaldi|microsoft-edge)/i,
            body: /^[a-z0-9.-]+\.[a-z]{2,}\n/i
        },
        apply: function (v) {
            var m = v.body.match(/^([a-z0-9.-]+)\n+([\s\S]*)$/i);
            v.origin = m[1].toLowerCase();
            v.body = m[2];
            var site = v.origin.replace(/^www\./, "").split(".")[0];
            v.appName = site;
            if (v.summary.toLowerCase() === site)
                v.summary = "";
        }
    },

    // Messenger writes "Sender: text" or "Sender to Group: text" as the
    // message. The sender line becomes the summary, the text the body.
    {
        name: "messenger",
        match: {
            origin: /(^|\.)messenger\.com$/
        },
        apply: function (v) {
            v.kind = "chat";
            var m = v.body.match(/^([^:\n]{1,80}): ([\s\S]+)$/);
            if (m) {
                v.summary = m[1];
                v.body = m[2];
            }
        }
    },

    {
        name: "google messages",
        match: {
            origin: /(^|\.)messages\.google\.com$/
        },
        apply: function (v) {
            v.kind = "chat";
            v.code = oneTimeCode(v.body || v.summary);
        }
    },

    // Claude Code notifies through kitty with its own name as the summary
    // and a one-line body. Fold it to header plus one line.
    {
        name: "claude code",
        match: {
            appName: "kitty",
            summary: "Claude Code"
        },
        apply: function (v) {
            v.appName = "Claude";
            v.summary = v.body;
            v.body = "";
            v.kind = "shell";
        }
    },

    // The one thing that punches through do-not-disturb: a critical alert
    // from the bare CLI. Critical alone is not enough, because chat apps
    // mark everything critical to force visibility.
    {
        name: "cli alarm",
        match: {
            appName: "notify-send",
            urgency: CRITICAL
        },
        apply: {
            bypassDnd: true
        }
    }

    // Shapes for further tweaks:
    //
    // { name: "discord is not an emergency",
    //   match: { appName: /^discord$/i, urgency: CRITICAL },
    //   apply: { urgency: NORMAL } },
    //
    // { name: "quiet download chatter",
    //   match: { appName: /^chromium/i, summary: /^download complete$/i },
    //   apply: { silent: true } },
    //
    // { name: "never",
    //   match: function (v) { return /unsubscribe/i.test(v.body); },
    //   apply: { drop: true } },
];

var CODE_WORD = /\b(code|otp|passcode|pin|one[- ]time|verification|2fa)\b/ig;
// No lookbehind: Qt's regex engine rejects it. The leading group keeps out
// amounts, decimals and phone numbers; an "X-" prefix (Google's "G-123456")
// is allowed through and not copied.
var CODE_DIGITS = /(^|[^\w.,$€£+#-])(?:[A-Z]-)?(\d{3}[ -]\d{3}|\d{4,8})(?!\w|[ .,-]\d)/g;

// The digit run nearest a word like "code", or "" without such a word: a
// message can carry an account suffix or a short-code sender as well.
function oneTimeCode(text) {
    text = String(text || "");
    var words = [];
    var m;
    CODE_WORD.lastIndex = 0;
    while ((m = CODE_WORD.exec(text)) !== null)
        words.push([m.index, m.index + m[0].length]);
    if (words.length === 0)
        return "";
    var best = "";
    var bestGap = Infinity;
    CODE_DIGITS.lastIndex = 0;
    while ((m = CODE_DIGITS.exec(text)) !== null) {
        var end = m.index + m[0].length;
        var start = end - m[2].length;
        for (var i = 0; i < words.length; i++) {
            var gap = start >= words[i][1] ? start - words[i][1] : words[i][0] - end;
            if (gap >= 0 && gap < bestGap) {
                bestGap = gap;
                best = m[2];
            }
        }
    }
    return best.replace(/[ -]/g, "");
}

function holds(view, field, want) {
    var have = view[field];
    if (want instanceof RegExp)
        return typeof have === "string" && want.test(have);
    if (typeof want === "string")
        return String(have === undefined || have === null ? "" : have).toLowerCase() === want.toLowerCase();
    return have === want;
}

function matches(rule, view) {
    if (typeof rule.match === "function")
        return rule.match(view) === true;
    for (var field in rule.match) {
        if (!holds(view, field, rule.match[field]))
            return false;
    }
    return true;
}

// A blocklist pattern: a regular expression if it is written between
// slashes, a case-insensitive substring otherwise.
function hits(value, pattern) {
    var expression = /^\/(.+)\/$/.exec(pattern);
    if (expression) {
        try {
            return new RegExp(expression[1], "i").test(value);
        } catch (error) {
            // A hand-edited pattern that will not compile blocks nothing,
            // rather than throwing inside the notification handler.
            return false;
        }
    }
    return String(value).toLowerCase().indexOf(pattern.toLowerCase()) >= 0;
}

function blockedBy(view, blocks) {
    for (var i = 0; i < blocks.length; i++) {
        var entry = blocks[i];
        if (!entry)
            continue;
        var app = String(entry.app || "");
        var text = String(entry.text || "");
        if (app === "" && text === "")
            continue;
        if (app !== "" && !hits(view.appName || "", app) && !hits(view.desktopEntry || "", app))
            continue;
        if (text !== "" && !hits((view.summary || "") + "\n" + (view.body || ""), text))
            continue;
        return entry;
    }
    return null;
}

function process(view, blocks) {
    for (var i = 0; i < RULES.length; i++) {
        var rule = RULES[i];
        if (!matches(rule, view))
            continue;
        if (typeof rule.apply === "function") {
            rule.apply(view);
        } else {
            for (var key in rule.apply)
                view[key] = rule.apply[key];
        }
        if (view.drop === true || rule.stop === true)
            break;
    }
    if (view.drop !== true && blocks) {
        var entry = blockedBy(view, blocks);
        if (entry) {
            view.drop = true;
            view.blockedBy = entry;
        }
    }
    return view;
}
