pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.sdk
import "ShelfData.js" as Data

PluginWindow {
    id: root
    required property point dockPoint
    required property bool overShelf
    required property bool suspended
    signal docked

    readonly property var shelf: plugin.main
    readonly property bool available: !suspended && !!shelf && !shelf.sending && shelf.gesture.requested
    readonly property bool canCheck: available && shelf.gesture.held && shelf.gesture.peekEnabled
    readonly property bool canShake: available && shelf.gesture.shakeEnabled
    enum Phase {
        Dormant,
        Checking,
        Probing,
        Offered,
        Retiring,
        Delivering
    }
    property int phase: ShakeDrop.Dormant
    property int attempt: 0
    readonly property bool checking: phase === ShakeDrop.Checking
    readonly property bool pending: checking || phase === ShakeDrop.Probing
    property bool painted: false
    readonly property bool offered: phase === ShakeDrop.Offered
    readonly property bool accepting: phase === ShakeDrop.Probing || offered
    onCanCheckChanged: if (!canCheck && checking)
        dismiss()
    onCanShakeChanged: if (!canShake && !checking && phase !== ShakeDrop.Dormant)
        dismiss()

    // Positions from Hyprland and dockPoint are logical pixels. Only design
    // dimensions and motion distances use the shell's UI scale.
    readonly property rect output: screen ? Qt.rect(screen.x, screen.y, screen.width, screen.height) : Qt.rect(0, 0, 0, 0)
    readonly property int targetWidth: Math.min(output.width, plugin.s(216))
    readonly property int targetHeight: Math.min(output.height, plugin.s(120))
    readonly property int radius: plugin.s(26)
    property point home
    property point direction
    property point pull
    property point origin
    property point cursor
    property bool receiving: false
    property var parcel: null

    // One temporary surface covers just the corridor to this screen's shelf.
    // Never move the Wayland surface underneath an active data offer.
    readonly property point destination: checking ? home : dockPoint
    readonly property int surfaceX: Math.max(0, Math.floor(Math.min(home.x, destination.x) - plugin.s(198)))
    readonly property int surfaceY: Math.max(0, Math.floor(Math.min(home.y, destination.y) - plugin.s(154)))
    visible: false
    layer: "overlay"
    keyboardFocus: false
    exclusiveZone: -1
    anchors.left: true
    anchors.right: true
    anchors.top: true
    anchors.bottom: true
    margins.left: surfaceX
    margins.right: Math.max(0, Math.floor(output.width - Math.max(home.x, destination.x) - plugin.s(198)))
    margins.top: surfaceY
    margins.bottom: Math.max(0, Math.floor(output.height - Math.max(home.y, destination.y) - plugin.s(154)))

    // The full-size catch zone is live from the first enter. Extend it only
    // towards the drag; letting the spring move the zone can cause leave loops.
    readonly property int hitX: Math.round(home.x - targetWidth / 2) - surfaceX
    readonly property int hitY: Math.round(home.y - targetHeight / 2) - surfaceY
    mask: Region {
        x: root.hitX + Math.min(0, root.pull.x)
        y: root.hitY + Math.min(0, root.pull.y)
        width: root.checking || root.accepting ? root.targetWidth + Math.abs(root.pull.x) : 0
        height: root.checking || root.accepting ? root.targetHeight + Math.abs(root.pull.y) : 0
    }

    function bounded(value, extent, size) {
        return Math.max(extent / 2, Math.min(size - extent / 2, value));
    }

    function probe(x, y, dx, dy, identify) {
        const localX = x - output.x, localY = y - output.y;
        if (suspended || overShelf || localX < 0 || localY < 0 || localX >= output.width || localY >= output.height)
            return;
        if (phase !== ShakeDrop.Dormant) {
            // A late relocation must not steal an active pocket. Once the drop
            // has been received, its flight is only artwork: a new drag wins.
            if (identify && accepting)
                return;
            // A fast pickup can outrun the first surface. Remap at the new
            // position: changing margins alone does not generate another enter.
            dismiss();
        }
        ++attempt;
        home = Qt.point(bounded(localX, targetWidth, output.width), bounded(localY, targetHeight, output.height));
        origin = cursor = Qt.point(localX, localY);
        direction = Qt.point(dx, dy);
        painted = false;
        phase = identify ? ShakeDrop.Checking : ShakeDrop.Probing;
        if (identify ? canCheck : canShake)
            visible = true;
        else
            dismiss();
    }

    function follow(x, y) {
        const dx = x - home.x, dy = y - home.y;
        if (Math.abs(dx) > targetWidth / 2 + radius || Math.abs(dy) > targetHeight / 2 + radius)
            return; // Synthetic layer-centre position, not pointer motion.
        cursor = Qt.point(x, y);
        const gain = Math.min(0.42, radius / Math.max(1, Math.hypot(dx, dy)));
        pull = Qt.point(bounded(home.x + Math.round(dx * gain), targetWidth, output.width) - home.x, bounded(home.y + Math.round(dy * gain), targetHeight, output.height) - home.y);
    }

    // Let Qt finish the current drag dispatch before withdrawing its target.
    function leave(previousAttempt) {
        if (previousAttempt !== attempt || landing.containsDrag)
            return;
        if (checking || phase === ShakeDrop.Probing)
            dismiss();
        else if (offered)
            retire();
    }

    function retire() {
        summon.stop();
        phase = ShakeDrop.Retiring;
        retreat.start();
    }

    function dismiss() {
        visible = false;
        phase = ShakeDrop.Dormant;
        summon.stop();
        retreat.stop();
        delivery.stop();
        pull = Qt.point(0, 0);
        parcel = null;
        growth = impulse = withdrawal = capture = flight = 0;
    }

    Connections {
        target: root.shelf.gesture
        function onPicked(x, y) {
            root.probe(x, y, 0, 0, true);
        }
    }
    Connections {
        target: root.shelf
        function onShaken(x, y, dx, dy) {
            root.probe(x, y, dx, dy, false);
        }
        function onUnloading() {
            root.dismiss();
        }
        function onItemsArrived(ids, duplicates) {
            // receive() publishes synchronously. Reuse its entry, including
            // on a duplicate, rather than requesting the Wayland payload twice.
            if (!root.receiving || !root.offered)
                return;
            const entries = root.shelf.entries;
            root.parcel = ids.length ? entries[entries.length - 1] : entries.find(item => item.id === duplicates[0]);
        }
    }
    // Wayland cannot send enter before the first buffer is attached. Don't
    // spend the response window waiting for the renderer to create that buffer.
    Connections {
        target: root.pending && !root.painted ? landing.Window.window : null
        function onFrameSwapped() {
            root.painted = true;
        }
    }
    Timer {
        interval: !root.painted ? 600 : root.checking ? 64 : 120
        running: root.pending
        onTriggered: root.dismiss()
    }

    DropArea {
        id: landing
        // Hyprland may report the centre of a newly mapped layer on enter,
        // outside the actual input mask. The mask alone defines the hit zone.
        anchors.fill: parent
        onEntered: event => {
            if (root.checking) {
                // Wayland only advertises a drag to a surface under the pointer.
                // Reject this offer and return the target to the app immediately.
                event.accepted = false;
                root.shelf.gesture.inspect(event);
                Qt.callLater(root.leave, root.attempt);
                return;
            }
            if (!root.accepting || !root.canShake || !Data.accepts(event)) {
                event.accepted = false;
                if (root.accepting)
                    Qt.callLater(root.leave, root.attempt);
                return;
            }
            event.accept(Qt.CopyAction);
            if (!root.offered) {
                root.shelf.gesture.inspect(event);
                root.phase = ShakeDrop.Offered;
                summon.start();
            }
            root.follow(root.origin.x, root.origin.y);
        }
        onPositionChanged: event => {
            if (!root.offered) {
                event.accepted = false;
                return;
            }
            event.accept(Qt.CopyAction);
            root.follow(event.x + root.surfaceX, event.y + root.surfaceY);
        }
        onExited: if (root.offered)
            Qt.callLater(root.leave, root.attempt)
        onDropped: event => {
            event.accepted = false;
            if (!root.offered || !root.canShake)
                return;
            const attempt = root.attempt;
            let received;
            root.receiving = true;
            try {
                received = root.shelf.receive(event);
            } finally {
                root.receiving = false;
            }
            if (received)
                event.accept(Qt.CopyAction);
            if (attempt !== root.attempt || !root.offered)
                return;
            if (!received) {
                root.retire();
                root.plugin.notify(root.plugin.name, root.plugin.t("failed"));
                return;
            }
            pocket.releasePoint = pocket.mapFromItem(landing, root.cursor.x - root.surfaceX, root.cursor.y - root.surfaceY);
            root.phase = ShakeDrop.Delivering;
            delivery.start();
        }
    }

    property real growth: 0
    property real impulse: 0
    property real withdrawal: 0
    property real capture: 0
    property real flight: 0
    property real followX: pull.x
    property real followY: pull.y
    Behavior on followX {
        enabled: root.offered
        SmoothedAnimation {
            duration: 125
            velocity: -1
        }
    }
    Behavior on followY {
        enabled: root.offered
        SmoothedAnimation {
            duration: 125
            velocity: -1
        }
    }

    ParallelAnimation {
        id: summon
        NumberAnimation {
            target: root
            property: "growth"
            from: 0.035
            to: 1
            duration: 240
            easing.type: Easing.OutBack
            easing.overshoot: 1.65
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "impulse"
                to: 1
                duration: 90
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "impulse"
                to: -0.18
                duration: 105
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: root
                property: "impulse"
                to: 0
                duration: 90
                easing.type: Easing.OutQuad
            }
        }
    }
    NumberAnimation {
        id: retreat
        target: root
        property: "withdrawal"
        to: 1
        duration: 175
        easing.type: Easing.InQuad
        onFinished: root.dismiss()
    }
    SequentialAnimation {
        id: delivery
        NumberAnimation {
            target: root
            property: "capture"
            to: 1
            duration: 260
        }
        NumberAnimation {
            target: root
            property: "flight"
            to: 1
            duration: 420
            easing.type: Easing.InOutCubic
        }
        onFinished: {
            root.dismiss();
            root.docked();
        }
    }

    DropPocket {
        id: pocket
        plugin: root.plugin
        visible: root.phase !== ShakeDrop.Dormant && !root.checking && root.phase !== ShakeDrop.Probing
        width: root.targetWidth
        height: root.targetHeight
        parcel: root.parcel
        capture: root.capture
        opening: Math.min(1, root.growth) * (1 - root.withdrawal)

        readonly property real kick: root.plugin.s(23) * root.impulse
        readonly property real aimX: root.bounded(root.home.x + root.followX + root.direction.x * kick, width, root.output.width)
        readonly property real aimY: root.bounded(root.home.y + root.followY + root.direction.y * kick, height, root.output.height)
        readonly property real startX: root.origin.x + (aimX - root.origin.x) * opening
        readonly property real startY: root.origin.y + (aimY - root.origin.y) * opening
        readonly property real dx: root.dockPoint.x - startX
        readonly property real dy: root.dockPoint.y - startY
        readonly property int side: root.dockPoint.x < root.output.width / 2 ? -1 : 1
        // Displace perpendicular to travel, bending inwards at either edge.
        readonly property real arc: 4 * root.flight * (1 - root.flight)
        readonly property real bend: side * (dy > 0 ? -1 : 1) * arc * Math.min(0.2, root.plugin.s(76) / Math.max(1, Math.hypot(dx, dy)))
        x: startX + dx * root.flight + dy * bend - width / 2 - root.surfaceX
        y: startY + dy * root.flight - dx * bend - height / 2 - root.surfaceY
        rotation: root.direction.x * root.impulse * 6 - side * arc * 11
        scale: root.growth * (1 - 0.94 * root.withdrawal) * (1 - 0.92 * root.flight)
        opacity: (1 - root.withdrawal) * Math.min(1, (1 - root.flight) * 7)
    }
}
