pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var plugin
    required property var list
    required property color accent
    required property bool expanded
    required property bool onLeftEdge
    property real departure: 0

    enabled: false
    visible: slide.running
    onExpandedChanged: if (!expanded && slide.running)
        retire()

    function retire() {
        slide.stop();
        copies.model = null;
    }

    function capture(ids) {
        retire();
        if (!expanded || !list.visible || !list.enabled || !list.height)
            return;

        // The model is about to change. Keep only the visible entries and
        // their old offsets, never references to the disposable delegates.
        const offset = list.contentY - list.originY;
        const first = Math.max(0, Math.floor(offset / list.rowHeight));
        const end = Math.min(list.count, Math.ceil((offset + list.height) / list.rowHeight));
        const rows = [];
        for (let i = first; i < end; ++i) {
            const source = list.itemAtIndex(i);
            if (!source?.visible || !source.entry || !ids.includes(source.entry.id))
                continue;
            rows.push({
                item: source.entry,
                top: source.y - list.contentY
            });
        }
        if (!rows.length)
            return;

        // Preserve the old viewport even if clearing the last rows collapses
        // the live ListView or removes the bundle above it immediately.
        const origin = list.mapToItem(root, 0, 0);
        viewport.x = origin.x;
        viewport.y = origin.y;
        viewport.width = list.width;
        viewport.height = list.height;
        departure = 0;
        copies.model = rows;
        slide.start();
    }

    Connections {
        target: root.plugin.main
        function onRowsRemoving(ids) {
            root.capture(ids);
        }
        function onRowsRestored() {
            root.retire();
        }
        function onStackLeaving() {
            root.retire();
        }
        function onItemsArrived() {
            root.retire();
        }
    }

    NumberAnimation {
        id: slide
        target: root
        property: "departure"
        to: 1
        duration: 260
        easing.type: Easing.InQuad
        onFinished: copies.model = null
    }

    Item {
        id: viewport
        clip: true
        Repeater {
            id: copies
            delegate: ShelfRow {
                required property var modelData
                plugin: root.plugin
                accent: root.accent
                onLeftEdge: root.onLeftEdge
                items: [modelData.item]
                y: modelData.top
                width: viewport.width
                rewind: root.departure
                enabled: false
            }
        }
    }
}
