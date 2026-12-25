pragma ComponentBehavior: Bound
import ".."
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../lcd" as Lcd
import "../services"

// The shell's side of screenshots, both driven over IPC:
//
//   qs -c retro ipc call screenshot timer screen|region|window
//   qs -c retro ipc call screenshot flash
//
// `timer` is the timed screenshot: a three second countdown in the OSD's LCD
// frame, then scripts/screenshot.sh takes the picture. For the things that
// cannot be captured with a key held: an open menu, a hover state, a drag.
// A region is drawn first and counted down after, so the three seconds go
// to setting the scene up rather than to dragging the box. Calling `timer`
// again while it counts cancels it.
//
// `flash` is the "taken" signal, in place of a notification: the focused
// screen blinks white like a camera. Whatever took the picture calls it once
// the image is captured, so the flash is never in it.
Scope {
    id: root

    readonly property int seconds: 3
    // Seconds left; also the number of lit bars and the digit shown.
    property int remaining: 0
    property bool counting: false
    property string mode: "screen"
    // slurp's "x,y wxh" for a region, empty otherwise.
    property string region: ""

    readonly property string script: Quickshell.env("HOME") + "/dotfiles/scripts/screenshot.sh"
    readonly property var camera: ["..###....", "#########", "#.......#", "#..###..#", "#.#...#.#", "#.#...#.#", "#..###..#", "#.......#", "#########"]

    function request(mode) {
        if (root.counting) {
            root.cancel();
            return;
        }
        // Between the countdown and the capture, or while a region is being
        // drawn: one screenshot at a time.
        if (captureDelay.running || capture.running || slurp.running)
            return;
        if (mode !== "screen" && mode !== "region" && mode !== "window") {
            console.warn("screenshot timer: unknown mode", mode);
            return;
        }
        root.mode = mode;
        root.region = "";
        if (mode === "region")
            slurp.running = true;
        else
            root.start();
    }

    function start() {
        root.remaining = root.seconds;
        root.counting = true;
    }

    function cancel() {
        root.counting = false;
    }

    // The screen that is flashing, empty when none is.
    property string flashScreen: ""
    property real flashOpacity: 0

    function flash() {
        root.flashScreen = Screens.focusedName;
        flashFade.restart();
    }

    NumberAnimation {
        id: flashFade

        target: root
        property: "flashOpacity"
        from: 0.85
        to: 0
        duration: 350
        easing.type: Easing.OutQuad
        onFinished: root.flashScreen = ""
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.counting
        onTriggered: {
            root.remaining--;
            if (root.remaining > 0)
                return;
            root.counting = false;
            captureDelay.start();
        }
    }

    // The panel unmaps first (its layer is no_anim in hyprland.lua) and the
    // capture starts 0.1s later, so the countdown is never in the picture.
    Timer {
        id: captureDelay

        interval: 100
        onTriggered: capture.running = true
    }

    Process {
        id: slurp

        command: ["slurp"]
        stdout: StdioCollector {
            // Empty when the selection was escaped: nothing to count down to.
            onStreamFinished: {
                root.region = text.trim();
                if (root.region !== "")
                    root.start();
            }
        }
    }

    // The script saves, copies and notifies, as it does for the untimed keys.
    Process {
        id: capture

        command: [root.script, root.mode]
        environment: ({
                "SCREENSHOT_REGION": root.region
            })
    }

    IpcHandler {
        target: "screenshot"

        function timer(mode: string): void {
            root.request(mode);
        }

        function cancel(): void {
            root.cancel();
        }

        function flash(): void {
            root.flash();
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow { // qmllint disable uncreatable-type
            required property var modelData

            visible: root.flashScreen === modelData.name
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "qs-screenshot-flash"
            // Over the bar too, not beside it.
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Rectangle {
                anchors.fill: parent
                color: "white"
                opacity: root.flashOpacity
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow { // qmllint disable uncreatable-type
            id: panel

            required property var modelData

            visible: root.counting
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "qs-screenshot-timer"
            exclusiveZone: 0
            color: "transparent"
            // Empty region: the scene being set up underneath takes every click.
            mask: Region {}
            implicitHeight: bezel.height + bezel.anchors.bottomMargin + bezel.shadowOffset + 4

            anchors {
                bottom: true
                left: true
                right: true
            }

            Lcd.Bezel {
                id: bezel

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 80

                Row {
                    spacing: 20

                    Lcd.PixelGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        rows: root.camera
                        cell: 7
                    }

                    // One bar a second.
                    Lcd.LcdBars {
                        anchors.verticalCenter: parent.verticalCenter
                        segments: root.seconds
                        filled: root.remaining
                        totalWidth: 96
                    }

                    Lcd.SevenSegment {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 33
                        height: 60
                        thickness: 7
                        digit: root.remaining
                    }
                }
            }
        }
    }
}
