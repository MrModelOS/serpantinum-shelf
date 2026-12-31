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
    readonly property bool left: plugin.setting("edge") === "left"
    readonly property int count: shelf.entries.length
    readonly property bool hasMini: count > 0 || shelf.stackCount > 1
    readonly property bool incoming: landing.containsDrag && !shelf.sending && !transfer.Drag.active && !mini.dragging
    readonly property bool peeking: shelf.gesture.fileDrag && !shaker.offered && !shelf.sending && !transfer.Drag.active && !mini.dragging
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
    readonly property int inset: plugin.s(14)
    readonly property int tabWidth: mini.implicitWidth
    readonly property int tabHeight: mini.implicitHeight
    property bool pinned: false
    property bool opened: false
    readonly property bool expanded: !transfer.fromMini && !mini.dragging && ((hasMini && opened) || pinned || incoming || invitation.running || notice.running || transfer.fromPanel || returnHold.running || (!hasMini && undoHere))
    readonly property real weight: Math.min(1, count / 16)
    readonly property int travelTime: revealMotion.duration
    property real reveal: 0
    property real compression: 0
    readonly property var inspected: deck.inspected

    // Keep the header at the top of the tallest page visited in this opening.
    property real tallest: 0
    readonly property real panelX: left ? inset : width - inset - panel.width
    readonly property real panelY: Math.max(0, Math.round((height - Math.max(tallest, panel.height)) / 2))
    readonly property real tabY: Math.round((height - tabHeight) / 2)

    function openPanel() {
        opened = hasMini || expanded;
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

    layer: "overlay"
    exclusiveZone: -1
    anchors.right: !left
    anchors.left: left
    implicitWidth: Math.min(screen.width, plugin.s(662))
    implicitHeight: Math.min(screen.height, Math.max(plugin.s(432), Math.round(screen.height * 0.55)))

    mask: Region {
        // Keep a single logical pixel for direct edge drops. During drag-out
        // the application underneath must be able to receive the whole offer.
        width: root.shelf.sending ? 0 : 1
        x: root.left ? 0 : root.width - width
        height: root.height
        Region {
            item: root.shelf.sending ? null : hitBox
        }
        // The extra reach exists only during a confirmed incoming transfer.
        // Never animate the hit test: reversing the artwork must not retrigger enter.
        Region {
            width: root.peeking ? Math.min(root.width, root.plugin.s(104)) : 0
            x: root.left ? 0 : root.width - width
            height: Math.min(root.height, root.plugin.s(164))
            y: Math.round((root.height - height) / 2)
        }
    }

    ShelfPalette {
        id: tones
        plugin: root.plugin
        items: !root.expanded && mini.browsing && mini.entry ? [mini.entry] : root.shelf.entries
    }
    ShakeDrop {
        id: shaker
        plugin: root.plugin
        overShelf: root.incoming
        screen: root.screen
        dockPoint: Qt.point(root.left ? root.tabWidth / 2 : root.screen.width - root.tabWidth / 2, root.screen.height / 2)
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
            if (!root.shelf.sending && !mini.dragging)
                invitation.restart();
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
            readonly property real foldedWidth: root.hasMini ? mini.width : 0
            readonly property real restWidth: foldedWidth + (root.plugin.s(60) - foldedWidth) * root.peek
            property real compactWidth: root.expanded ? launchWidth : restWidth
            Behavior on compactWidth {
                enabled: !root.expanded && !mini.visible && root.reveal > 0 && !root.peeking
                NumberAnimation {
                    duration: 95
                    easing.type: Easing.OutCubic
                }
            }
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
            visible: opacity > 0
            opacity: root.hasMini ? 1 : root.reveal + (1 - root.reveal) * Math.min(1, root.peek)
            radius: root.plugin.s(16) + root.plugin.s(5) * root.reveal + root.plugin.s(32) * root.reveal * (1 - root.reveal) + swell * 0.6
            topLeftRadius: root.left ? radius * root.reveal : radius
            bottomLeftRadius: topLeftRadius
            topRightRadius: root.left ? radius : radius * root.reveal
            bottomRightRadius: topRightRadius
            readonly property real invitationAmount: Math.min(1, root.peek) * Math.max(0, 1 - 2 * root.reveal)
            color: Qt.tint(root.theme.base, Qt.alpha(tones.accent, 0.035 * (1 - root.reveal) + 0.09 * invitationAmount))
            border.color: root.incoming ? tones.accent : Qt.tint(root.theme.surface1, Qt.alpha(tones.accent, 0.14 + (1 - root.reveal) * (mini.browsing ? 0.46 : 0.11) + 0.4 * invitationAmount))
            border.width: root.incoming ? root.plugin.s(2) : 1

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
                accent: tones.accent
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
                    height: root.incoming ? Math.max(naturalHeight, (Math.min(root.height, root.tallest) + root.tabHeight) / 2) : naturalHeight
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
                        accent: tones.accent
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
                        accent: tones.accent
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
            accent: tones.accent
            x: root.left ? -hitBox.offset : parent.width - width + hitBox.offset
            y: root.tabY - hitBox.y
            width: exposedWidth
            height: implicitHeight
            transformOrigin: root.left ? Item.Left : Item.Right
            scale: 1 - 0.09 * root.compression
            opacity: Math.max(0, 1 - 2 * root.reveal) * Math.max(0, 1 - root.peek)
            visible: root.hasMini && opacity > 0
            enabled: (!root.expanded && !root.peeking) || dragging
            onOpenRequested: root.openPanel()
            onDragRequested: (selection, thumbnail, gesture) => transfer.start(selection, thumbnail, gesture, true)
        }
        ShelfActions {
            id: actions
            plugin: root.plugin
            screen: root.screen
            accent: tones.accent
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
            accent: tones.accent
            entry: root.candidate
            availableHeight: root.height - 2 * root.inset
        }
    }
}
