pragma ComponentBehavior: Bound
import QtQuick

Loader {
    id: root
    required property var plugin
    required property var list
    required property color accent
    required property bool expanded
    readonly property var shelf: plugin.main
    readonly property var service: shelf.archive
    readonly property FoldBody body: item as FoldBody

    active: false
    enabled: false
    onExpandedChanged: if (!expanded)
        active = false
    onVisibleChanged: if (!visible)
        active = false

    // Snapshot positions, not delegates: even a tiny pack can replace the model
    // and scroll the list to its new end before the first card lands.
    function covers(items) {
        const rowHeight = plugin.s(56);
        const first = Math.max(0, Math.floor((list.contentY - list.originY) / rowHeight));
        const end = Math.min(list.count, first + Math.ceil(list.height / rowHeight) + 1);
        const visibleRows = new Map();
        for (let i = first; i < end; ++i) {
            const row = list.itemAtIndex(i);
            if (!row?.entry)
                continue;
            const thumb = row.thumbnail;
            const center = thumb.mapToItem(root, thumb.width / 2, thumb.height / 2);
            if (center.y >= list.y && center.y <= list.y + list.height)
                visibleRows.set(row.entry.id, center);
        }

        const cards = [];
        for (let i = items.length - 1; i >= 0 && cards.length < 3; --i) {
            const center = visibleRows.get(items[i].id);
            if (center)
                cards.push({
                    entry: items[i],
                    center
                });
        }
        // If a selection is offscreen, take its newest covers from the fan.
        for (let i = items.length - 1; i >= 0 && cards.length < 3; --i) {
            if (visibleRows.has(items[i].id))
                continue;
            const offset = cards.length === 0 ? 0 : cards.length === 1 ? 1 : -1;
            cards.push({
                entry: items[i],
                center: Qt.point(plugin.s(65 + offset * 19), plugin.s(41))
            });
        }
        return cards;
    }

    Connections {
        target: root.service
        function onFoldStarted(originId, items) {
            root.active = false;
            if (!root.expanded || !root.visible || root.shelf.activeId !== originId)
                return;
            root.active = true;
            root.body.start(root.covers(items));
        }
        function onFoldEnded(originId, success) {
            if (!root.active)
                return;
            if (success && root.shelf.activeId === originId)
                root.body.finish();
            else
                root.active = false;
        }
        function onCanRunChanged() {
            if (!root.service.canRun)
                root.active = false;
        }
    }

    Connections {
        target: root.shelf
        enabled: root.active
        function onStackLeaving() {
            root.active = false;
        }
        function onRowsRemoving() {
            root.active = false;
        }
        function onRowsRestored() {
            root.active = false;
        }
        function onSendingChanged() {
            if (root.shelf.sending)
                root.active = false;
        }
        function onSelectedIdsChanged() {
            // appendArchive selects the ZIP synchronously between clearing busy
            // and emitting foldEnded. All other selection changes interrupt us.
            if (root.service.busy || root.body.packed)
                root.active = false;
        }
    }

    sourceComponent: FoldBody {}
    component FoldBody: Item {
        id: fold
        readonly property real homeX: root.plugin.s(65)
        property real homeY: Math.min(height / 2, root.plugin.s(41))
        property real intake: 0
        property real closure: 0
        property bool packed: false

        Behavior on homeY {
            NumberAnimation {
                duration: 105
                easing.type: Easing.OutCubic
            }
        }

        function start(cards) {
            sources.model = cards;
            gather.start();
        }
        function finish() {
            packed = true;
            if (!gather.running)
                seal.start();
        }

        ZipTeeth {
            id: parcel
            readonly property real reveal: Math.max(0, Math.min(1, (fold.intake - 0.4) * 2.2))
            plugin: root.plugin
            accent: root.accent
            closure: fold.closure
            x: fold.homeX - width / 2
            y: fold.homeY - height / 2
            opacity: reveal
            scale: 0.6 + 0.4 * reveal + 0.07 * (1 - closure)
            rotation: -7 * (1 - closure)
        }

        Repeater {
            id: sources
            delegate: Preview {
                required property int index
                required property var modelData
                readonly property real phase: Math.max(0, Math.min(1, (fold.intake - index * 0.08) / 0.84))
                readonly property real travel: phase * phase * (3 - 2 * phase)
                readonly property real bow: 4 * phase * (1 - phase)
                plugin: root.plugin
                items: [modelData.entry]
                width: root.plugin.s(38)
                height: width
                x: modelData.center.x * (1 - travel) + fold.homeX * travel + width * bow * (0.65 + index * 0.25) - width / 2
                y: modelData.center.y * (1 - travel) + fold.homeY * travel - height / 2
                scale: 1 + 0.1 * bow - 0.45 * travel
                rotation: (index === 1 ? -11 : 9) * bow
                opacity: Math.min(1, (1 - phase) * 4)
                z: 3 - index
            }
        }

        // The pull can travel partway while Python is busy, but cannot latch
        // until success. Fast packs keep the same stroke without delaying data.
        ParallelAnimation {
            id: gather
            NumberAnimation {
                target: fold
                property: "intake"
                to: 1
                duration: 304
            }
            SequentialAnimation {
                PauseAnimation {
                    duration: 183
                }
                NumberAnimation {
                    target: fold
                    property: "closure"
                    to: 0.72
                    duration: 160
                    easing.type: Easing.InOutSine
                }
            }
            onFinished: {
                sources.model = null;
                if (fold.packed)
                    seal.start();
            }
        }
        SequentialAnimation {
            id: seal
            NumberAnimation {
                target: fold
                property: "closure"
                to: 1
                duration: 107
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: fold
                property: "opacity"
                to: 0
                duration: 105
                easing.type: Easing.InQuad
            }
            onFinished: if (root.item === fold)
                root.active = false
        }
    }
}
