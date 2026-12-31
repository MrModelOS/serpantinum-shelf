pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: archive
    required property var plugin
    property Process current: null
    property int stackId: -1
    readonly property bool busy: stackId !== -1
    readonly property bool canRun: plugin.permissions.has("exec")
    signal foldStarted(int originId, var items)
    signal foldEnded(int originId, bool success)

    onCanRunChanged: {
        if (!canRun && busy) {
            const originId = stackId;
            cancel();
            if (plugin.main.activeId === originId)
                plugin.main.feedback("noAccess");
        }
    }
    Component.onDestruction: cancel()

    function cancel() {
        const job = current;
        if (!job)
            return;
        const originId = stackId;
        current = null;
        stackId = -1;
        // Destroying Process immediately can kill Python before it unwinds.
        job.running = false;
        foldEnded(originId, false);
    }

    function pack(items, originId) {
        if (!canRun) {
            plugin.main.feedback("noAccess");
            return;
        }
        if (busy) {
            plugin.main.feedback("packing");
            return;
        }
        if (!items.length || items.some(item => item.kind !== "file")) {
            plugin.main.feedback("zipUnsafe");
            return;
        }

        // A cancelled job can exit after the next job has already started.
        const job = packer.createObject(archive) as Process;
        current = job;
        stackId = originId;
        plugin.main.feedback("packing");
        job.running = true;
        if (current !== job)
            return;
        job.write(JSON.stringify(items.map(item => item.value)));
        job.stdinEnabled = false;
        foldStarted(originId, items);
    }

    function finish(job, code, uri) {
        if (current !== job || !canRun)
            return;
        const originId = stackId;
        current = null;
        stackId = -1;
        const success = code === 0 && uri.startsWith("file:///");
        if (success)
            plugin.main.appendArchive(originId, uri);
        foldEnded(originId, success);
        if (plugin.main.activeId === originId)
            plugin.main.feedback(success ? "zipReady" : code === -1 ? "zipMissing" : code === 3 ? "zipUnsafe" : "zipFailed");
    }

    readonly property Component packer: Component {
        Process {
            id: helper
            command: ["python3", "-I", archive.plugin.path + "/archive.py", archive.plugin.runDir + "/archives"]
            stdinEnabled: true
            stdout: StdioCollector {
                id: output
            }
            onExited: (code, status) => archive.finish(helper, status === 0 ? code : 1, output.text.trim())
            onRunningChanged: if (!running) {
                archive.finish(helper, -1, "");
                helper.destroy();
            }
        }
    }
}
