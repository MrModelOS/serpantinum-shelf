pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

QtObject {
    id: root
    required property var plugin
    readonly property bool allowed: plugin.permissions.has("clipboard")
    readonly property bool canRun: allowed && plugin.permissions.has("exec")
    property Process current: null
    signal copied
    signal failed(string key)

    onCanRunChanged: {
        if (!canRun && current) {
            cancel();
            failed("noAccess");
        }
    }
    Component.onDestruction: cancel()

    function cancel() {
        const previous = current;
        if (!previous)
            return;
        current = null;
        previous.running = false;
        previous.destroy();
    }

    function copy(text) {
        cancel();
        if (!allowed || !plugin.clipboard) {
            failed("noAccess");
            return;
        }
        if (text.includes("\0")) {
            failed("failedAction");
            return;
        }
        if (!canRun) {
            // Clipboard-only grants allow SDK dispatch but provide no success receipt.
            plugin.clipboard.copy(text);
            return;
        }

        // A fresh process owns each request. Late exits cannot confirm a newer copy.
        const job = writer.createObject(root) as Process;
        current = job;
        job.running = true;
        if (current !== job)
            return;
        job.write(text);
        job.stdinEnabled = false;
    }

    function finish(job, success) {
        if (current !== job)
            return;
        current = null;
        job.destroy();
        if (!canRun)
            failed("noAccess");
        else if (success)
            copied();
        else
            failed("failedAction");
    }

    readonly property Component writer: Component {
        Process {
            id: worker
            command: ["wl-copy", "--"]
            stdinEnabled: true
            onExited: (code, status) => root.finish(worker, code === 0 && status === 0)
            // Failure to start emits runningChanged without exited.
            onRunningChanged: if (!running)
                root.finish(worker, false)
        }
    }
}
