pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.sdk

Item {
    id: root
    required property var plugin
    required property bool onLeftEdge
    property color accent: theme.mauve
    readonly property var theme: plugin.theme
    readonly property var shelf: plugin.main
    readonly property var entries: shelf.entries
    readonly property int count: entries.length
    readonly property int index: cursor >= 0 && cursor < count ? cursor : count - 1
    readonly property var entry: entries[index]
    readonly property string title: entry ? entry.title || plugin.t("image") : plugin.t("empty")
    readonly property bool dragging: handle.active
    readonly property bool browsing: visible && enabled && (hover.hovered || tap.pressed || dragging)
    readonly property int browseWidth: plugin.s(266)
    readonly property int inward: onLeftEdge ? 1 : -1
    readonly property real shutWidth: implicitWidth - (implicitWidth - plugin.s(32)) * sink
    readonly property real exposedWidth: shutWidth + opening * (browseWidth + plugin.s(4) * pullX - shutWidth)
    signal openRequested
    signal dragRequested(var selection, Item thumbnail, var gesture)

    implicitWidth: plugin.s(42)
    implicitHeight: plugin.s(count ? 72 : 64)
    clip: true

    // Only the inside edge moves. The host uses this same width for its input region.
    property real opening: browsing ? 1 : 0
    property real sink: resting ? 1 : 0
    property real pullX: browsing && hover.hovered ? Math.max(-1, Math.min(1, ((onLeftEdge ? hover.point.scenePosition.x : root.Window.window.width - hover.point.scenePosition.x) - plugin.s(26)) / plugin.s(100))) : 0
    property real pullY: browsing && hover.hovered ? Math.max(-1, Math.min(1, 2 * hover.point.position.y / height - 1)) : 0
    Behavior on opening {
        NumberAnimation {
            duration: 225
            easing.type: Easing.OutCubic
        }
    }
    Behavior on sink {
        NumberAnimation {
            duration: root.resting ? 430 : 145
            easing.type: Easing.InOutSine
        }
    }
    Behavior on pullX {
        NumberAnimation {
            duration: 115
            easing.type: Easing.OutCubic
        }
    }
    Behavior on pullY {
        NumberAnimation {
            duration: 115
            easing.type: Easing.OutCubic
        }
    }

    property bool resting: false
    readonly property bool idle: visible && enabled && !browsing && !shelf.sending
    function wake() {
        resting = false;
        if (idle)
            rest.restart();
        else
            rest.stop();
    }
    Timer {
        id: rest
        interval: 18000
        onTriggered: root.resting = true
    }
    onIdleChanged: wake()
    Component.onCompleted: wake()

    // Keep the last browse across hover visits, but never reuse an index in a new list.
    property int cursor: -1
    onEntriesChanged: {
        cursor = -1;
        book.finish();
        packet.reset();
        wheel.reset();
        wake();
    }
    onBrowsingChanged: if (!browsing)
        book.finish()
    function cycle(steps) {
        const next = ((index + steps) % count + count) % count;
        if (next === index)
            return;
        book.begin(steps > 0 ? 1 : -1);
        cursor = next;
    }

    Item {
        id: rail
        width: root.shutWidth + (root.plugin.s(54) - root.shutWidth) * root.opening
        height: parent.height
        x: root.onLeftEdge ? 0 : parent.width - width

        Item {
            id: packet
            width: root.plugin.s(30) + root.plugin.s(12) * root.opening - root.plugin.s(4) * root.sink * (1 - root.opening)
            height: width
            x: (parent.width - width) / 2 + root.inward * root.plugin.s(3) * root.pullX
            y: (parent.height - height) / 2 - (root.count ? root.plugin.s(11) * (1 - root.opening) : 0) + root.plugin.s(3) * root.pullY

            Rectangle {
                anchors.fill: parent
                radius: width * 0.2
                rotation: -root.inward * 8
                color: Qt.alpha(root.accent, 0.32)
                opacity: 1 - root.opening
                visible: root.count > 1 && opacity > 0
            }
            // Newest-first, as in Preview. Don't decode hidden cards or repeat the cover.
            Repeater {
                model: root.opening > 0 ? Math.min(2, Math.max(0, root.count - 1)) : 0
                delegate: Preview {
                    id: peek
                    required property int index
                    readonly property real delay: index ? 0.6 : 0.12
                    readonly property real spreadOut: Math.max(0, (root.opening - delay) / (1 - delay))
                    readonly property var following: root.entries[(root.index + root.count - index - 1) % root.count]
                    plugin: root.plugin
                    items: following ? [following] : []
                    width: parent.width * 0.88
                    height: width
                    z: 2 - index
                    opacity: spreadOut
                    x: (parent.width - width) / 2 + root.inward * root.plugin.s(index ? 17 : 10) * spreadOut
                    y: (parent.height - height) / 2 + root.plugin.s(index ? -7 : 7) * spreadOut
                    rotation: root.inward * (index ? -13 : 10) * spreadOut
                }
            }

            property bool carrying: false
            property real pickup: 0
            function reset() {
                carrying = false;
                lift.stop();
                settle.stop();
                pickup = 0;
            }
            function take() {
                settle.stop();
                carrying = true;
                lift.restart();
            }
            function release(cancelled) {
                if (!carrying)
                    return;
                carrying = false;
                lift.stop();
                settle.cancelled = cancelled;
                settle.restart();
            }
            NumberAnimation {
                id: lift
                target: packet
                property: "pickup"
                to: 1
                duration: 120
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                id: settle
                property bool cancelled: false
                target: packet
                property: "pickup"
                to: 0
                duration: cancelled ? 275 : 150
                easing.type: cancelled ? Easing.OutBack : Easing.OutCubic
                easing.overshoot: 1.35
            }
            Item {
                id: cover
                width: parent.width
                height: parent.height
                z: 3
                x: root.inward * (root.plugin.s(2) + root.plugin.s(3) * root.opening) * packet.pickup
                y: -root.plugin.s(5) * packet.pickup
                rotation: -root.inward * 5 * packet.pickup
                scale: press + 0.09 * packet.pickup
                property real press: tap.pressed && !packet.carrying ? 0.92 : 1
                Behavior on press {
                    NumberAnimation {
                        duration: 90
                        easing.type: Easing.OutCubic
                    }
                }
                RectangularShadow {
                    anchors.fill: parent
                    visible: opacity > 0
                    opacity: Math.max(0, packet.pickup)
                    radius: width * 0.2
                    blur: root.plugin.s(9)
                    offset: Qt.vector2d(0, root.plugin.s(5))
                    color: Qt.alpha(root.theme.crust, 0.58)
                }
                LeafTurn {
                    id: book
                    anchors.fill: parent
                    plugin: root.plugin
                    entry: root.entry
                    onDragReleased: cancelled => packet.release(cancelled)
                }
                PluginIcon {
                    visible: !root.entry
                    anchors.centerIn: parent
                    text: "󰉒"
                    font.pixelSize: Math.round(root.plugin.s(23) + root.plugin.s(7) * root.opening)
                    color: root.accent
                }
            }
        }
        Rectangle {
            opacity: Math.max(0, 1 - root.opening * 3)
            visible: root.count > 0 && opacity > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.plugin.s(8)
            height: root.plugin.s(18)
            width: Math.min(parent.width, Math.max(height, badge.implicitWidth + root.plugin.s(8)))
            radius: height / 2
            color: Qt.alpha(root.accent, 0.15)
            RollingNumber {
                id: badge
                anchors.centerIn: parent
                value: root.count
                badge: true
                ink: root.accent
                pixelSize: root.plugin.s(11)
            }
        }
    }

    Column {
        id: caption
        readonly property real inset: root.plugin.s(root.count > 1 ? 72 : 60) + root.plugin.s(3) * root.pullX
        x: root.onLeftEdge ? inset : parent.width - inset - width
        width: root.browseWidth - root.plugin.s(root.count > 1 ? 83 : 72)
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.plugin.s(2)
        opacity: Math.max(0, (root.opening - 0.48) / 0.52)
        visible: opacity > 0
        Row {
            x: root.onLeftEdge ? 0 : parent.width - width
            PluginText {
                id: label
                text: root.plugin.t("stack").replace("%1", root.shelf.activeIndex + 1) + (root.count ? "   ·   " : "")
                color: root.accent
                font.pixelSize: root.plugin.s(11)
                font.weight: Font.DemiBold
            }
            RollingNumber {
                id: position
                visible: root.count > 0
                value: root.index + 1
                direction: book.progress < 1 ? book.direction : 0
                ink: root.accent
                pixelSize: label.font.pixelSize
            }
            PluginText {
                visible: root.count > 0
                text: " / "
                color: root.accent
                font: label.font
            }
            RollingNumber {
                visible: root.count > 0
                value: root.count
                ink: root.accent
                pixelSize: label.font.pixelSize
            }
        }
        PluginText {
            width: parent.width
            horizontalAlignment: root.onLeftEdge ? Text.AlignLeft : Text.AlignRight
            text: root.title
            textFormat: Text.PlainText
            maximumLineCount: 1
            elide: root.entry?.kind === "file" ? Text.ElideMiddle : Text.ElideRight
            font.pixelSize: root.plugin.s(14)
            font.weight: Font.DemiBold
        }
        PluginText {
            width: parent.width
            horizontalAlignment: root.onLeftEdge ? Text.AlignLeft : Text.AlignRight
            text: root.plugin.t(root.count ? "miniHint" : "hint")
            color: root.theme.subtext1
            font.pixelSize: root.plugin.s(11)
            minimumPixelSize: root.plugin.s(9)
            fontSizeMode: Text.HorizontalFit
        }
    }

    HoverHandler {
        id: hover
        cursorShape: root.entry ? Qt.OpenHandCursor : Qt.PointingHandCursor
    }
    TapHandler {
        id: tap
        property int pressedId: -1
        property int pressedStack: -1
        readonly property bool samePress: pressedStack === root.shelf.activeId && pressedId === (root.entry?.id ?? -1)
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: if (pressed) {
            pressedId = root.entry?.id ?? -1;
            pressedStack = root.shelf.activeId;
            book.finish();
        }
        onTapped: if (samePress)
            root.openRequested()
    }
    // A replacement stack can arrive while the host is grabbing the cover.
    QtObject {
        id: capture
        readonly property bool active: handle.active && tap.samePress && packet.carrying
    }
    DragHandler {
        id: handle
        target: null
        enabled: !!root.entry
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.ClosedHandCursor
        onActiveChanged: {
            if (!active) {
                if (!root.shelf.sending)
                    packet.release(true);
            } else if (tap.samePress && !root.shelf.sending) {
                packet.take();
                root.dragRequested(book.thumbnail.items, book.thumbnail, capture);
            }
        }
    }
    WheelHandler {
        id: wheel
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: root.browsing && root.count > 1 && !tap.pressed && !root.dragging && !root.shelf.sending
        property real pending: 0
        function reset() {
            pending = 0;
            wheelRest.stop();
        }
        onEnabledChanged: reset()
        onWheel: event => {
            event.accepted = true;
            const angle = event.angleDelta.y;
            if (angle && angle % 120 === 0) {
                reset();
                root.cycle(-angle / 120);
                return;
            }
            // Keep the fractional remainder even if the previous leaf is still turning.
            const pixels = event.pixelDelta.y;
            const delta = pixels || angle;
            if (pending * delta < 0)
                pending = 0;
            pending += delta;
            wheelRest.restart();
            const threshold = pixels ? root.plugin.s(56) : 120;
            const steps = Math.trunc(pending / threshold);
            if (!steps)
                return;
            pending -= steps * threshold;
            root.cycle(-steps);
        }
    }
    Timer {
        id: wheelRest
        interval: 190
        onTriggered: wheel.pending = 0
    }

    Accessible.role: Accessible.Button
    Accessible.name: plugin.t("title") + ": " + title
    Accessible.onPressAction: openRequested()
}
