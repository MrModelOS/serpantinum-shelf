import QtQuick
import qs.sdk
import "ShelfData.js" as Data

PluginMain {
    id: shelf
    readonly property bool onLeftEdge: plugin.setting("edge", "right") === "left"
    readonly property int position: {
        const value = plugin.setting("position", 50);
        return Number.isFinite(value) ? Math.max(0, Math.min(100, Math.round(value))) : 50;
    }
    readonly property bool alwaysVisible: plugin.setting("emptyTab", "auto") === "always"

    // Publish the index and stacks together so changing the last stack is atomic.
    property var deck: Data.createDeck()
    readonly property var stacks: deck.stacks
    readonly property int stackCount: stacks.length
    readonly property int totalCount: stacks.reduce((sum, stack) => sum + stack.entries.length, 0)
    // An empty page must not hide another stack or its pending Undo.
    readonly property bool keepTab: alwaysVisible || !detector.tracksDrags || totalCount > 0 || zipper.busy || stacks.some(stack => stack.undo !== null)
    readonly property int activeIndex: deck.index
    readonly property var current: deck.stacks[deck.index]
    readonly property int activeId: current.id
    readonly property var entries: current.entries
    readonly property var files: entries.filter(item => item.kind === "file")
    readonly property var selectedIds: current.selectedIds
    readonly property var selectedFiles: selectedIds.size ? files.filter(item => selectedIds.has(item.id)) : []
    readonly property var bundle: selectedFiles.length ? selectedFiles : files
    readonly property bool canUndo: current.undo !== null
    readonly property var undoScreen: current.undo && current.undo.screen
    property bool sending: false
    property alias archive: zipper
    property alias gesture: detector
    signal reveal
    signal feedback(string key)
    signal shaken(real x, real y, real dx, real dy)
    signal stackLeaving(string kind, int direction)
    signal itemsArrived(var ids, var duplicates)
    signal rowsRemoving(var ids)
    signal rowsRestored(var ids)

    ShelfArchive {
        id: zipper
        plugin: shelf.plugin
    }
    ShelfShake {
        id: detector
        plugin: shelf.plugin
    }

    function newStack() {
        stackLeaving("new", 1);
        deck = Data.addStack(deck);
    }

    function switchTo(index) {
        if (Number.isInteger(index) && index >= 0 && index < stackCount)
            switchBy(index - activeIndex);
    }

    function switchBy(step, wheel) {
        if (!Number.isInteger(step))
            return;
        const index = ((activeIndex + step) % stackCount + stackCount) % stackCount;
        if (index === activeIndex)
            return;
        stackLeaving(wheel ? "wheel" : "switch", step > 0 ? 1 : -1);
        deck = Object.assign({}, deck, {
            index
        });
    }

    function closeStack() {
        const next = Data.closeStack(deck, archive.busy ? archive.stackId : null);
        if (next === deck)
            return;
        stackLeaving("close", next.index < activeIndex ? -1 : 1);
        deck = next;
    }

    function receive(event) {
        const incoming = Data.readDrop(event);
        if (!incoming.length)
            return false;
        appendItems(incoming);
        return true;
    }

    function appendArchive(stackId, uri) {
        appendItems([Data.uri(uri)], stackId);
    }

    function appendItems(incoming, archiveId) {
        const target = archiveId === undefined ? activeId : archiveId;
        const ids = [], duplicates = [];
        const next = Data.append(deck, incoming, archiveId, ids, duplicates);
        if (next !== deck)
            deck = next;
        if (target === activeId && (ids.length || duplicates.length))
            itemsArrived(ids, duplicates);
    }

    function toggle(id) {
        if (files.length < 2 || !files.some(item => item.id === id))
            return;
        const ids = new Set(selectedIds);
        if (!ids.delete(id))
            ids.add(id);
        deck = Data.updateStack(deck, activeIndex, {
            selectedIds: ids
        });
    }

    function clearSelection() {
        if (selectedIds.size)
            deck = Data.updateStack(deck, activeIndex, {
                selectedIds: new Set()
            });
    }

    function discard(ids, screen) {
        const next = Data.discard(deck, ids, screen, Date.now());
        if (next === deck)
            return;
        rowsRemoving(next.stacks[next.index].undo.removedIds);
        deck = next;
        expiry.schedule();
    }

    function dismissUndo() {
        if (canUndo)
            deck = Data.updateStack(deck, activeIndex, {
                undo: null
            });
    }

    function undo() {
        const saved = current.undo;
        if (!saved)
            return;
        deck = Data.restore(deck, Date.now());
        if (entries === saved.entries)
            rowsRestored(saved.removedIds);
    }

    // One timer for all stacks. Switching stacks never extends an undo window.
    Timer {
        id: expiry
        function schedule() {
            let next = Infinity;
            for (const stack of shelf.stacks) {
                if (stack.undo)
                    next = Math.min(next, stack.undo.until);
            }
            if (next === Infinity)
                return;
            interval = Math.max(1, next - Date.now());
            restart();
        }
        onTriggered: {
            shelf.deck = Data.expire(shelf.deck, Date.now());
            schedule();
        }
    }

    function fileCount(n) {
        const last = n % 10, tens = n % 100;
        const form = tens >= 11 && tens <= 14 ? "many" : last === 1 ? "one" : last >= 2 && last <= 4 ? "few" : "many";
        return plugin.t(form).replace("%1", n);
    }

    Ipc {
        function reveal() {
            shelf.reveal();
        }
        function count(): int {
            return shelf.totalCount;
        }
    }
}
