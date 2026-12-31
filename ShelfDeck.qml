pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Item {
    id: root
    required property var plugin
    required property color accent
    required property bool onLeftEdge
    required property bool incoming
    required property real reveal
    required property bool expanded
    required property real availableHeight
    required property point dropPoint
    readonly property var shelf: plugin.main
    readonly property int count: shelf.entries.length
    readonly property var inspected: expanded && !incoming ? cards.hoveredRow : null
    readonly property bool moving: cards.moving || glide.running || cards.switching || shuffle.moving
    readonly property ShelfRow groupCard: bundle.item as ShelfRow
    readonly property var groupThumbnail: groupCard?.thumbnail ?? null
    signal impact
    signal dragRequested(var selection, Item thumbnail, var gesture)
    signal removeRequested(int id)
    signal actionsRequested(var row, point where)

    implicitHeight: count ? cards.y + cards.height : plugin.s(96)
    onIncomingChanged: Qt.callLater(cards.syncPosition)
    onExpandedChanged: if (!expanded)
        cards.finishMotion()

    Connections {
        target: root.shelf
        function onStackLeaving(kind, direction) {
            cards.leave(kind);
        }
        function onRowsRemoving(ids) {
            cards.removing(ids);
        }
        function onRowsRestored(ids) {
            cards.arrive(ids, [], true);
        }
        function onItemsArrived(ids, duplicates) {
            cards.arrive(ids, duplicates, false);
        }
    }

    ShelfShuffle {
        id: shuffle
        anchors.fill: parent
        plugin: root.plugin
        accent: root.accent
        list: cards
        expanded: root.expanded
        onLeftEdge: root.onLeftEdge
    }
    Item {
        id: page
        anchors.fill: parent
        opacity: shuffle.pageOpacity
        // The trail still shows the old stack, but even a transparent page takes clicks.
        enabled: !shuffle.moving
        transform: [
            Scale {
                origin.x: page.width / 2
                origin.y: page.height / 2
                xScale: shuffle.pageScaleX
                yScale: shuffle.pageScaleY
            },
            Rotation {
                origin.x: page.width / 2
                origin.y: page.height / 2
                angle: shuffle.pageAngle
            },
            Translate {
                x: shuffle.pageX
                y: shuffle.pageY
            }
        ]

        Loader {
            id: bundle
            width: parent.width
            active: root.shelf.files.length > 1
            sourceComponent: ShelfRow {
                id: groupRow
                plugin: root.plugin
                group: true
                accent: root.accent
                receiving: root.incoming
                items: root.shelf.bundle
                onLeftEdge: root.onLeftEdge
                reveal: root.reveal
                rank: 0
                onActionsRequested: where => root.actionsRequested(groupRow, where)
                onDragRequested: (selection, thumbnail, gesture) => root.dragRequested(selection, thumbnail, gesture)
            }
        }
        ListView {
            id: cards
            readonly property real rowHeight: root.plugin.s(56)
            readonly property int capacity: Math.max(1, Math.min(6, Math.floor((root.availableHeight - y) / rowHeight)))
            readonly property int firstVisible: Math.max(0, Math.floor((contentY - originY) / rowHeight))
            readonly property int endVisible: Math.min(count, Math.ceil((contentY - originY + height) / rowHeight))
            property var hoveredRow: null
            y: bundle.active ? bundle.height + root.plugin.s(6) : 0
            width: parent.width
            height: root.count ? rowHeight * Math.min(root.count + (root.incoming ? 1 : 0), capacity) : 0
            snapMode: ListView.SnapToItem
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            acceptedButtons: Qt.NoButton
            model: root.shelf.entries
            // Reserve real space after the last entry, without creating an entry or a selectable delegate.
            footer: Item {
                width: cards.width
                height: root.incoming && root.count ? cards.rowHeight : 0
            }
            delegate: ShelfRow {
                id: card
                required property int index
                required property var modelData
                plugin: root.plugin
                accent: root.accent
                receiving: root.incoming
                width: cards.width
                items: [modelData]
                onLeftEdge: root.onLeftEdge
                reveal: root.reveal
                rank: Math.max(0, index - cards.firstVisible) + (bundle.active ? 1 : 0)
                onInspectingChanged: {
                    if (inspecting)
                        cards.hoveredRow = card;
                    else if (cards.hoveredRow === card)
                        cards.hoveredRow = null;
                }
                onActionsRequested: where => root.actionsRequested(card, where)
                onDragRequested: (selection, thumbnail, gesture) => root.dragRequested(selection, thumbnail, gesture)
                onRemoveRequested: id => root.removeRequested(id)
            }
            ScrollBar.vertical: ScrollBar {
                id: scrollBar
                width: root.plugin.s(5)
                policy: cards.contentHeight > cards.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                onPressedChanged: if (pressed)
                    cards.interrupt()
            }
            onMovementStarted: interrupt()

            // Positions are per window, in row units, and never retain the model or its payloads.
            readonly property var positions: new Map()
            readonly property var rewindPositions: new Map()
            property bool switching: false
            property real beforeDrop: -1
            property real editPosition: -1
            property var pending: null

            function offset() {
                if (beforeDrop >= 0)
                    return beforeDrop;
                if (editPosition >= 0)
                    return editPosition;
                if (switching)
                    return positions.get(root.shelf.activeId) ?? 0;
                const y = glide.running ? glide.to : contentY;
                return Math.max(0, Math.min(count - capacity, (y - originY) / rowHeight));
            }

            function interrupt() {
                glide.stop();
                echo.stop();
                echo.matches = null;
            }

            function finishMotion() {
                if (glide.running)
                    glide.complete();
                interrupt();
            }

            function leave(kind) {
                const id = root.shelf.activeId;
                if (kind === "close") {
                    positions.delete(id);
                    rewindPositions.delete(id);
                } else if (!switching || editPosition >= 0)
                    positions.set(id, offset());
                interrupt();
                cancelFlick();
                hoveredRow = null;
                pending = null;
                editPosition = beforeDrop = -1;
                switching = true;
                Qt.callLater(syncPosition);
            }

            function removing(ids) {
                // Both edits reset the array model. Undo needs the original viewport,
                // not the surviving card's offset or the destination of a running glide.
                interrupt();
                const entries = root.shelf.entries;
                const top = Math.min(entries.length, offset());
                rewindPositions.set(root.shelf.activeId, top);
                let next = ids.length === entries.length ? 0 : top;
                if (next >= 1) {
                    const removed = new Set(ids);
                    for (let i = 0; i < Math.floor(top); ++i) {
                        if (removed.has(entries[i].id))
                            --next;
                    }
                }
                editPosition = next;
                beforeDrop = -1;
                pending = null;
                Qt.callLater(syncPosition);
            }

            function arrive(ids, duplicates, restore) {
                interrupt();
                if (restore) {
                    const stack = root.shelf.activeId;
                    editPosition = rewindPositions.get(stack) ?? -1;
                    rewindPositions.delete(stack);
                    beforeDrop = -1;
                }
                if (pending && pending.restore === restore) {
                    for (const id of ids)
                        pending.fresh.add(id);
                    for (const id of duplicates)
                        pending.matches.add(id);
                } else
                    pending = {
                        fresh: new Set(ids),
                        matches: new Set(duplicates),
                        restore
                    };
                Qt.callLater(syncPosition);
            }

            // One layout pass after both the stack binding and the list model have changed.
            function syncPosition() {
                forceLayout();
                const changes = pending;
                pending = null;
                let target = editPosition;
                if (target < 0 && switching)
                    target = positions.get(root.shelf.activeId) ?? 0;
                if (target < 0 && beforeDrop >= 0 && !root.incoming)
                    target = beforeDrop;
                const restorePosition = switching && !changes && !root.incoming;
                switching = false;
                editPosition = -1;
                if (!root.incoming)
                    beforeDrop = -1;
                if (target >= 0 && !(changes && changes.fresh.size && !changes.restore)) {
                    const rows = Math.max(0, Math.min(count - capacity, target));
                    moveTo(originY + rows * rowHeight, restorePosition ? 1.5 : 0);
                }
                if (root.incoming && count) {
                    if (beforeDrop < 0)
                        beforeDrop = offset();
                    cancelFlick();
                    const end = originY + Math.max(0, count + 1 - capacity) * rowHeight;
                    moveTo(end, 1);
                }
                if (changes)
                    showChanges(changes);
            }

            // Approach a remembered location over at most a couple of cards, even in a long list.
            function moveTo(target, distance) {
                interrupt();
                if (root.expanded && distance > 0 && Math.abs(contentY - target) > 1) {
                    const travel = distance * rowHeight;
                    contentY = Math.max(target - travel, Math.min(target + travel, contentY));
                    glide.to = target;
                    glide.start();
                } else
                    contentY = target;
            }

            function visibleMatch(ids) {
                for (let i = firstVisible; i < endVisible; ++i) {
                    if (ids.has(root.shelf.entries[i].id))
                        return i;
                }
                return -1;
            }

            function revealMatch(ids, keepVisible) {
                let index = visibleMatch(ids);
                if (index >= 0 && keepVisible)
                    return true;
                if (index < 0)
                    index = root.shelf.entries.findIndex(entry => ids.has(entry.id));
                if (index < 0)
                    return false;
                positionViewAtIndex(index, ListView.Contain);
                forceLayout();
                return true;
            }

            function knock(ids) {
                if (!revealMatch(ids))
                    return;
                for (let i = firstVisible; i < endVisible; ++i) {
                    if (ids.has(root.shelf.entries[i].id))
                        (itemAtIndex(i) as ShelfRow)?.animateEntry("duplicate", 0);
                }
            }

            function showChanges(changes) {
                const fresh = changes.fresh;
                const matches = changes.matches;
                if (!root.incoming) {
                    cancelFlick();
                    if (changes.restore)
                        revealMatch(fresh, true);
                    else if (fresh.size)
                        positionViewAtEnd();
                }
                forceLayout();
                if (!root.expanded)
                    return;
                const first = visibleMatch(fresh);
                if (first >= 0) {
                    if (!changes.restore) {
                        root.impact();
                        root.groupCard?.animateEntry("impact", 90);
                    }
                    for (let i = firstVisible; i < endVisible; ++i) {
                        const id = root.shelf.entries[i].id;
                        if (fresh.has(id))
                            (itemAtIndex(i) as ShelfRow)?.animateEntry(changes.restore ? "restore" : "toss", (i - first) * 28);
                        else if (!changes.restore && !matches.has(id) && first - i <= 3)
                            (itemAtIndex(i) as ShelfRow)?.animateEntry("impact", (first - i) * 32);
                    }
                }
                if (!matches.size || root.incoming)
                    return;
                // Mixed batches can span opposite ends of the stack. Let the toss land first.
                if (first >= 0 && visibleMatch(matches) < 0) {
                    echo.matches = matches;
                    echo.restart();
                } else
                    knock(matches);
            }

            NumberAnimation {
                id: glide
                target: cards
                property: "contentY"
                duration: 215
                easing.type: Easing.OutCubic
            }
            Timer {
                id: echo
                property var matches: null
                interval: 380
                onTriggered: {
                    cards.knock(matches);
                    matches = null;
                }
            }
        }

        DropSlot {
            plugin: root.plugin
            accent: root.accent
            empty: !root.count
            incoming: root.incoming
            width: parent.width
            y: empty ? 0 : cards.y + cards.height - cards.rowHeight
            height: root.height - y
            dropPoint: Qt.point(root.dropPoint.x, root.dropPoint.y - y)
        }
    }
    RowRewind {
        anchors.fill: parent
        plugin: root.plugin
        list: cards
        accent: root.accent
        expanded: root.expanded
        onLeftEdge: root.onLeftEdge
        z: 3
    }
    ZipFold {
        anchors.fill: parent
        // Dragging the scrollbar sets contentY without starting a Flickable movement.
        visible: cards.enabled && !root.moving && !scrollBar.pressed
        plugin: root.plugin
        list: cards
        accent: root.accent
        expanded: root.expanded
        z: 4
    }
}
