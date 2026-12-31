pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.sdk
import "ShelfData.js" as Data

PluginWindow {
    id: root
    readonly property var shelf: plugin.main
    readonly property var theme: plugin.theme
    readonly property bool left: shelf.onLeftEdge
    readonly property int count: shelf.entries.length
    readonly property bool incoming: visible && landing.containsDrag && !shelf.sending && !transfer.Drag.active && !mini.dragging
    readonly property bool peeking: visible && shelf.gesture.acceptedDrag && !shaker.offered && !shelf.sending && !transfer.Drag.active && !mini.dragging
    property real slide: peeking ? 1 : 0
    readonly property real peek: Math.max(0, slide)
    Behavior on slide {
        NumberAnimation {
            duration: root.peeking ? 230 : 175
            easing.type: root.peeking ? Easing.OutBack : Easing.InOutCubic
            easing.overshoot: 1.1
        }
    }
    readonly property bool undoHere: shelf.canUndo && shelf.undoScreen === screen
    readonly property bool packing: shelf.archive.busy && shelf.archive.stackId === shelf.activeId
    // Keep the entire surface, including the expanded drag target, clear of Quick Actions.
    readonly property int edgeGap: Math.max(3, Math.round(plugin.s(3)))
    readonly property int inset: plugin.s(14)
    readonly property int tabWidth: mini.implicitWidth
    readonly property int tabHeight: Math.min(screen.height, mini.implicitHeight)
    // Keep the entire drag reach on this output. Move the bounded surface first,
    // then move the tab within it when the surface reaches the top or bottom.
    readonly property int reachHeight: Math.min(screen.height, plugin.s(164))
    readonly property real dockY: reachHeight / 2 + (screen.height - reachHeight) * shelf.position / 100
    readonly property int surfaceY: Math.max(0, Math.min(screen.height - implicitHeight, Math.round(dockY - implicitHeight / 2)))
    readonly property real centerY: dockY - surfaceY
    readonly property int tabY: Math.round(centerY - tabHeight / 2)
    property bool pinned: false
    property bool opened: false
    readonly property bool expanded: visible && !transfer.fromMini && !mini.dragging && (opened || pinned || incoming || invitation.running || notice.running || transfer.fromPanel || returnHold.running || (!count && shelf.stackCount === 1 && undoHere))
    readonly property real weight: Math.min(1, count / 16)
    readonly property int travelTime: revealMotion.duration
    property real reveal: 0
    property real compression: 0
    readonly property var inspected: deck.inspected

    // Keep the header at the top of the tallest page visited in this opening.
    property real tallest: 0
    readonly property real panelX: left ? inset : width - inset - panel.width
    readonly property real panelY: {
        const spare = Math.max(0, implicitHeight - tallest);
        const pad = Math.min(plugin.s(10), Math.floor(spare / 2));
        return Math.max(pad, Math.min(spare - pad, Math.round(centerY - tallest / 2)));
    }

    function openPanel() {
        opened = true;
        if (hover.hovered)
            linger.stop();
        else
            linger.restart();
    }

    function feedback(key) {
        notice.key = key;
        notice.restart();
    }

    function pulse() {
        spring.stop();
        compression = 1;
        spring.start();
    }

    onExpandedChanged: {
        // Freeze both tracks before reversing. Only the edge can overshoot;
        // the curtain and its ranked rows always run between zero and one.
        travel.stop();
        const opening = expanded;
        const target = opening ? 1 : 0;
        const distance = Math.min(1, Math.max(Math.abs(target - reveal), Math.abs(target - frame.reach)));
        const duration = Math.round(((opening ? 270 : 210) + 34 * weight) * Math.sqrt(distance));
        revealMotion.from = reveal;
        revealMotion.to = target;
        revealMotion.duration = duration;
        revealMotion.easing.type = opening ? Easing.OutCubic : Easing.InOutCubic;
        reachMotion.from = frame.reach;
        reachMotion.to = target;
        reachMotion.duration = duration;
        reachMotion.easing.type = !opening ? Easing.InOutCubic : frame.reach < 1 ? Easing.OutBack : Easing.OutCubic;
        if (opening) {
            frame.launchWidth = frame.restWidth;
            tallest = panel.naturalHeight;
            if (hover.hovered && !incoming)
                opened = true;
        } else {
            opened = false;
            actions.close();
        }
        travel.start();
    }
    onIncomingChanged: if (incoming) {
        actions.close();
        notice.stop();
    }
    ParallelAnimation {
        id: travel
        NumberAnimation {
            id: revealMotion
            target: root
            property: "reveal"
        }
        NumberAnimation {
            id: reachMotion
            target: frame
            property: "reach"
            easing.overshoot: 0.72
        }
    }
    SpringAnimation {
        id: spring
        target: root
        property: "compression"
        to: 0
        spring: 4 - root.weight
        damping: 0.32 + 0.04 * root.weight
        epsilon: 0.01
    }

    // Mapping the Wayland surface can synchronously notify screen changes.
    // Apply visibility after the shell has resolved the output.
    visible: false
    Binding {
        target: root
        property: "visible"
        value: !root.plugin.shell.isFullscreen(root.screen)
        delayed: true
    }
    layer: "overlay"
    exclusiveZone: -1
    anchors.top: true
    anchors.right: !root.left
    anchors.left: root.left
    margins {
        top: root.surfaceY
        left: root.left ? root.edgeGap : 0
        right: root.left ? 0 : root.edgeGap
    }
    implicitWidth: Math.min(screen.width - edgeGap, plugin.s(662))
    implicitHeight: Math.min(screen.height, Math.max(plugin.s(432), Math.round(screen.height * 0.55)))

    mask: Region {
        // Give input back immediately, even while the last tab is sliding out.
        item: !root.shelf.sending && (root.expanded || root.shelf.keepTab) ? hitBox : null
        // The extra reach exists only during a confirmed incoming transfer.
        // Never animate the hit test: reversing the artwork must not retrigger enter.
        Region {
            width: root.peeking ? Math.min(root.width, root.plugin.s(104)) : 0
            x: root.left ? 0 : root.width - width
            height: root.reachHeight
            y: Math.round(root.centerY - height / 2)
        }
    }

    ShakeDrop {
        id: shaker
        plugin: root.plugin
        suspended: !root.visible
        overShelf: root.incoming
        screen: root.screen
        readonly property real dockInset: root.edgeGap + root.tabWidth / 2
        dockPoint: Qt.point(root.left ? dockInset : root.screen.width - dockInset, root.dockY)
        onDocked: {
            // The stacks are shared, but this drop belongs to this screen.
            invitation.restart();
            root.pulse();
        }
    }

    Timer {
        id: notice
        property string key
        interval: 1700
    }
    Timer {
        id: invitation
        interval: 2800
    }
    Timer {
        id: returnHold
        interval: 180
    }
    Timer {
        id: linger
        interval: 850
        onTriggered: {
            actions.close();
            root.opened = false;
        }
    }
    Connections {
        target: root.shelf
        function onReveal() {
            if (root.visible && root.plugin.shell.focusedScreen === root.screen && !root.shelf.sending && !mini.dragging)
                invitation.restart();
            else
                invitation.stop();
        }
        function onFeedback(key) {
            if (root.expanded && !root.shelf.sending)
                root.feedback(key);
        }
        function onActiveIdChanged() {
            notice.stop();
            actions.close();
        }
        function onEntriesChanged() {
            actions.close();
        }
    }

    DropArea {
        id: landing
        anchors.fill: parent
        onEntered: event => {
            if (root.shelf.sending || transfer.Drag.active || mini.dragging || !Data.accepts(event)) {
                event.accepted = false;
                return;
            }
            root.shelf.gesture.inspect(event);
            event.accept(Qt.CopyAction);
        }
        onPositionChanged: event => event.accept(Qt.CopyAction)
        onDropped: event => {
            event.accepted = false;
            const before = root.count;
            if (!root.shelf.receive(event)) {
                root.plugin.notify(root.plugin.name, root.plugin.t("failed"));
                return;
            }
            event.accept(Qt.CopyAction);
            invitation.stop();
            root.openPanel();
            if (root.count === before)
                root.feedback("duplicate");
        }
    }

    ShelfTransfer {
        id: transfer
        plugin: root.plugin
        groupThumbnail: deck.groupThumbnail
        onFinished: returning => {
            // Let the card land before folding. A compact pickup never summons the panel.
            if (returning)
                returnHold.restart();
            else
                returnHold.stop();
            root.opened = false;
            invitation.stop();
            notice.stop();
            linger.stop();
        }
    }

    Item {
        id: hitBox
        property real restingTab: root.shelf.keepTab ? 1 : 0
        Behavior on restingTab {
            NumberAnimation {
                duration: 165
                easing.type: Easing.InOutCubic
            }
        }
        // Follow the existing drag and panel animations, including rapid reversals.
        opacity: Math.min(1, Math.max(restingTab, root.peek, root.reveal))
        visible: opacity > 0
        transform: Translate {
            x: (root.left ? -1 : 1) * root.tabWidth * (1 - hitBox.opacity)
        }

        // Reserve the entire receiving path on drag enter, even before the first frame.
        // A folding panel, on the other hand, immediately gives input back to the desktop.
        readonly property real offset: root.expanded && !root.incoming ? frame.gap : 0
        readonly property real menuHeight: actions.opened ? actions.implicitHeight : 0
        x: root.left ? offset : parent.width - width - offset
        y: !root.expanded ? root.tabY : root.incoming ? Math.min(root.panelY, frame.frameY) : Math.min(parent.height - height, Math.max(0, Math.round(frame.frameY + (frame.height - height) / 2)))
        width: !root.expanded ? (mini.visible ? mini.width : 0) : root.incoming ? Math.max(panel.width + root.inset, frame.width + frame.gap) : frame.width
        height: !root.expanded ? root.tabHeight : root.incoming ? Math.max(root.panelY + panel.height, frame.frameY + frame.height) - Math.min(root.panelY, frame.frameY) : Math.max(frame.height, menuHeight)

        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (!root.expanded || root.incoming || transfer.fromPanel || returnHold.running)
                    return;
                if (hovered) {
                    linger.stop();
                    root.opened = true;
                } else
                    linger.restart();
            }
        }

        // One plate throughout compact browsing, pickup, unfolding and the reverse curtain.
        Rectangle {
            id: frame
            property real launchWidth: root.tabWidth
            readonly property real restWidth: mini.width + (root.plugin.s(60) - mini.width) * root.peek
            readonly property real compactWidth: root.expanded ? launchWidth : restWidth
            property real reach: 0
            readonly property real progress: Math.max(0, Math.min(1, reach))
            readonly property real resistance: Math.max(0, reach - 1) * root.plugin.s(270)
            readonly property real squash: 0.025 * root.compression * progress
            readonly property real baseHeight: root.tabHeight + (panel.height - root.tabHeight) * progress

            // Measure attraction against the unperturbed target, never against its own motion.
            property real stretch: root.incoming ? root.plugin.s(5) : 0
            property real pullX: root.incoming ? Math.max(-1, Math.min(1, 2 * (landing.drag.x - root.panelX) / panel.width - 1)) * root.plugin.s(4) : 0
            property real pullY: root.incoming ? Math.max(-1, Math.min(1, 2 * (landing.drag.y - root.panelY) / panel.height - 1)) * root.plugin.s(4) : 0
            Behavior on stretch {
                NumberAnimation {
                    duration: 190
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.15
                }
            }
            Behavior on pullX {
                NumberAnimation {
                    duration: 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on pullY {
                NumberAnimation {
                    duration: 100
                    easing.type: Easing.OutCubic
                }
            }
            readonly property real swell: stretch * progress
            readonly property real gap: (root.inset + (root.left ? pullX : -pullX)) * progress + resistance - swell
            readonly property real frameY: root.tabY + (root.panelY - root.tabY + pullY) * progress + (baseHeight - height) / 2
            x: root.left ? gap - hitBox.offset : hitBox.width - width - gap + hitBox.offset
            y: frameY - hitBox.y
            width: (compactWidth + (panel.width - compactWidth) * progress) * (1 - squash) + 2 * swell
            height: baseHeight * (1 - squash) + 2 * swell
            radius: root.plugin.s(16) + root.plugin.s(5) * root.reveal + root.plugin.s(32) * root.reveal * (1 - root.reveal) + swell * 0.6
            readonly property real invitationAmount: Math.min(1, root.peek) * Math.max(0, 1 - 2 * root.reveal)
            color: Qt.tint(root.theme.base, Qt.alpha(root.theme.mauve, 0.16 * invitationAmount))

            RectangularShadow {
                z: -1
                anchors.fill: parent
                radius: frame.radius
                blur: root.plugin.s(24)
                offset: Qt.vector2d(0, root.plugin.s(4))
                color: Qt.alpha(root.theme.crust, 0.52)
                opacity: root.reveal
                visible: opacity > 0
            }

            PocketMark {
                plugin: root.plugin
                accent: root.theme.mauve
                opening: Math.min(1, root.peek)
                stretch: root.peek
                opacity: frame.invitationAmount
                visible: opacity > 0
                anchors.centerIn: parent
                scale: 0.48 + 0.24 * root.peek
                rotation: (root.left ? -1 : 1) * 16 * (1 - root.peek)
            }

            Item {
                id: curtain
                anchors.fill: parent
                clip: root.reveal < 1 || frame.progress < 1
                opacity: Math.min(1, 2 * root.reveal)
                visible: opacity > 0
                enabled: root.expanded && !actions.opened && !root.incoming

                // Layout stays at full size. The mask and transforms gather it to the edge
                // without ever reflowing rows or changing ListView capacity during travel.
                Item {
                    id: panel
                    readonly property real depth: (root.left ? -1 : 1) * (1 - root.reveal)
                    x: root.left ? frame.swell : parent.width - width - frame.swell
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(root.width - 2 * root.inset, root.plugin.s(336))
                    readonly property real naturalHeight: deck.y + deck.implicitHeight + root.plugin.s(10)
                    // After a tall stack, a pinned short page can end above the tab.
                    // Stretch only the drop slot so the visible target meets the edge.
                    height: root.incoming ? Math.max(naturalHeight, root.tabY + root.tabHeight - root.panelY) : naturalHeight
                    onNaturalHeightChanged: if (root.expanded && naturalHeight > root.tallest)
                        root.tallest = naturalHeight
                    transform: Scale {
                        origin.x: root.left ? 0 : panel.width
                        origin.y: panel.height / 2
                        xScale: (0.72 + 0.28 * root.reveal) * (1 - frame.squash)
                        yScale: (root.reveal + (1 - root.reveal) * root.tabHeight / panel.height) * (1 - frame.squash)
                    }
                    StackBar {
                        id: header
                        plugin: root.plugin
                        screen: root.screen
                        accent: root.theme.mauve
                        pinned: root.pinned
                        incoming: root.incoming
                        undoHere: root.undoHere
                        status: root.incoming ? (root.count ? "drop" : "") : notice.running ? notice.key : root.packing ? "packing" : ""
                        y: root.plugin.s(10)
                        z: 1
                        width: deck.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        opacity: Math.min(1, root.reveal * 1.6)
                        transform: Translate {
                            x: panel.depth * root.plugin.s(14)
                        }
                        onPinRequested: {
                            root.pinned = !root.pinned;
                            root.openPanel();
                        }
                    }
                    ShelfDeck {
                        id: deck
                        plugin: root.plugin
                        accent: root.theme.mauve
                        onLeftEdge: root.left
                        incoming: root.incoming
                        reveal: root.reveal
                        expanded: root.expanded
                        availableHeight: root.height - y - root.plugin.s(30)
                        y: header.y + header.height + root.plugin.s(10)
                        height: panel.height - y - root.plugin.s(10)
                        width: parent.width - root.plugin.s(20)
                        anchors.horizontalCenter: parent.horizontalCenter
                        dropPoint: Qt.point(landing.drag.x - root.panelX - x, landing.drag.y - root.panelY - y)
                        transform: Translate {
                            x: panel.depth * root.plugin.s(52)
                        }
                        onDragRequested: (selection, thumbnail, gesture) => transfer.start(selection, thumbnail, gesture, false)
                        onRemoveRequested: id => root.shelf.discard(new Set([id]), root.screen)
                        onActionsRequested: (row, where) => {
                            if (returnHold.running)
                                root.openPanel();
                            actions.openFor(row, where);
                        }
                        onImpact: if (!shaker.receiving)
                            root.pulse()
                    }
                }
            }
        }

        ShelfMini {
            id: mini
            plugin: root.plugin
            onLeftEdge: root.left
            x: root.left ? -hitBox.offset : parent.width - width + hitBox.offset
            y: root.tabY - hitBox.y
            width: exposedWidth
            height: root.tabHeight
            transformOrigin: root.left ? Item.Left : Item.Right
            scale: 1 - 0.09 * root.compression
            opacity: hitBox.restingTab * Math.max(0, 1 - 2 * root.reveal) * Math.max(0, 1 - root.peek)
            visible: opacity > 0
            enabled: (!root.expanded && !root.peeking) || dragging
            onOpenRequested: root.openPanel()
            onDragRequested: (selection, thumbnail, gesture) => transfer.start(selection, thumbnail, gesture, true)
        }
        ShelfActions {
            id: actions
            plugin: root.plugin
            screen: root.screen
            anchors.fill: parent
            z: 2
        }
    }

    // Previews stay outside the input mask, so they cannot obstruct a drop target.
    readonly property var candidate: inspected && expanded && !incoming && !actions.opened && !shelf.sending && !deck.moving ? inspected.entry : null
    onCandidateChanged: {
        if (candidate)
            peekDelay.restart();
        else
            peekDelay.stop();
    }
    Timer {
        id: peekDelay
        interval: 380
    }
    Loader {
        width: parent.width - panel.width - root.inset * 3
        x: root.left ? panel.width + 2 * root.inset : root.inset
        y: {
            if (!active || !root.inspected)
                return 0;
            const center = root.inspected.mapToItem(parent, 0, root.inspected.height / 2).y;
            return Math.round(Math.max(root.inset, Math.min(center - height / 2, parent.height - root.inset - height)));
        }
        active: !!root.candidate && !peekDelay.running && width > root.plugin.s(160)
        sourceComponent: ShelfPeek {
            plugin: root.plugin
            entry: root.candidate
            availableHeight: root.height - 2 * root.inset
        }
    }
}
