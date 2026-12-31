import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Item {
    id: root
    required property var plugin
    property bool loaded: false
    property bool closing: false
    readonly property bool peekEnabled: plugin.setting("dragPeek")
    readonly property bool shakeEnabled: plugin.setting("shake")
    readonly property bool requested: loaded && (shakeEnabled || peekEnabled)
        && plugin.grantedList.indexOf("exec") >= 0 && plugin.grantedList.indexOf("compositor") >= 0
        && plugin.compositor?.name === "hyprland"
        && !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && Hyprland.monitors.values.length > 0
    readonly property string mode: !requested ? "" : shakeEnabled && peekEnabled ? "both" : shakeEnabled ? "shake" : "peek"
    property bool held: false
    property bool inspected: false
    property bool fileDrag: false
    signal picked(real x, real y)

    function finish() {
        held = false;
        inspected = false;
        fileDrag = false;
    }

    function inspect(event) {
        // Only metadata is available until the user drops. Never request the
        // URL list, a portal transfer key, text, or pixels on a hover.
        if (!held || !peekEnabled)
            return;
        inspected = true;
        fileDrag = event.hasUrls && (event.supportedActions & Qt.CopyAction) !== 0;
    }

    function start() {
        if (!requested || closing || worker.running)
            return;
        worker.command = ["python3", "-I", plugin.path + "/shake.py", mode];
        worker.stdinEnabled = true;
        worker.running = true;
    }

    function stop() {
        finish();
        if (!worker.stdinEnabled)
            return;
        closing = true;
        worker.stdinEnabled = false;
    }

    // SDK 2.8.0 has no plugin.run; newer SDKs can terminate a job twice on
    // revocation. Own the pipe and let EOF finish teardown before restarting.
    Process {
        id: worker
        onRunningChanged: {
            if (running)
                return;
            root.finish();
            stdinEnabled = false;
            if (root.closing) {
                root.closing = false;
                if (root.requested)
                    Qt.callLater(root.start);
            } else if (root.requested) {
                root.plugin.log.warn(root.plugin.t("shakeUnavailable"));
                root.plugin.main.feedback("shakeUnavailable");
            }
        }
    }

    onModeChanged: {
        if (worker.running)
            stop();
        else if (requested)
            start();
    }
    Component.onDestruction: stop()

    Connections {
        target: root.plugin.main
        function onLoaded() {
            root.loaded = true;
        }
        function onUnloading() {
            root.loaded = false;
        }
        function onSendingChanged() {
            if (root.plugin.main.sending)
                root.finish();
        }
    }

    Connections {
        target: root.requested ? Hyprland : null
        function onRawEvent(event) {
            if (root.closing)
                return;
            if (event.name === "configreloaded") {
                root.finish();
                if (worker.running)
                    worker.write("reload\n");
                else
                    root.start();
                return;
            }
            if (event.name !== "custom" || !worker.running || root.plugin.main.sending)
                return;
            if (event.data === "mrmodel.shelf.end") {
                root.finish();
                return;
            }
            if (root.peekEnabled && !root.inspected && event.data.startsWith("mrmodel.shelf.pick ")) {
                const pick = /^mrmodel\.shelf\.pick (-?\d+) (-?\d+)$/.exec(event.data);
                if (pick) {
                    root.held = true;
                    root.picked(Number(pick[1]), Number(pick[2]));
                }
                return;
            }
            if (!root.shakeEnabled)
                return;
            const match = /^mrmodel\.shelf\.shake (-?\d+) (-?\d+) (-?\d+) (-?\d+)$/.exec(event.data);
            if (!match)
                return;
            const dx = Number(match[3]), dy = Number(match[4]);
            const length = Math.hypot(dx, dy);
            if (length > 0)
                root.plugin.main.shaken(Number(match[1]), Number(match[2]), dx / length, dy / length);
        }
    }
}
