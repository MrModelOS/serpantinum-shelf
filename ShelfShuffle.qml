pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var plugin
    required property color accent
    required property var list
    required property bool expanded
    required property bool onLeftEdge
    enabled: false

    property string kind: ""
    property int direction: 1
    readonly property bool wheel: kind === "wheel"
    readonly property bool birth: kind === "new"
    readonly property bool closing: kind === "close"
    readonly property int inward: onLeftEdge ? 1 : -1
    readonly property int duration: wheel ? 225 : closing ? 245 : birth ? 335 : 300
    readonly property bool moving: flight.running
    property real retreat: 1
    property real arrival: 0
    property real blend: 1

    // Keep the outside edge of each accordion leaf fixed as it folds.
    readonly property real pageScaleX: 1 - arrival * (wheel ? 0.76 : birth ? 0.32 : 0.095)
    readonly property real pageScaleY: 1 - arrival * (birth ? 0.42 : wheel ? 0.045 : 0.095)
    readonly property real pageX: wheel ? direction * width * (1 - pageScaleX) / 2 : width * arrival * (birth ? inward * 0.16 : direction * (closing ? 0.13 : 0.2))
    readonly property real pageY: arrival * plugin.s(birth ? 27 : wheel ? 0 : 7)
    readonly property real pageAngle: arrival * (wheel || closing ? 0 : birth ? inward * 8 : direction * 4)
    readonly property real pageOpacity: blend

    onExpandedChanged: if (!expanded)
        flight.stop()
    onVisibleChanged: if (!visible)
        flight.stop()
    Connections {
        target: root.plugin.main
        enabled: root.expanded && root.visible
        function onStackLeaving(kind, direction) {
            flight.stop();
            root.kind = kind;
            root.direction = direction;
            trail.height = root.height;
            trail.tint = root.accent;
            trail.active = true;
            flight.start();
        }
    }
    ParallelAnimation {
        id: flight
        onStopped: {
            trail.active = false;
            root.arrival = 0;
            root.blend = 1;
        }
        NumberAnimation {
            target: root
            property: "retreat"
            from: 0
            to: 1
            duration: root.duration
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "arrival"
            from: 1
            to: 0
            duration: root.duration
            easing.type: root.wheel ? Easing.OutCubic : Easing.OutBack
            easing.overshoot: 0.95
        }
        NumberAnimation {
            target: root
            property: "blend"
            from: 0
            to: 1
            duration: Math.round(root.duration * (root.birth ? 0.84 : 0.73))
            easing.type: Easing.InOutQuad
        }
    }

    Loader {
        id: trail
        property color tint
        active: false
        width: root.width
        opacity: 1 - root.blend
        readonly property real compression: root.retreat * (root.wheel ? 0.82 : root.closing ? 0.25 : 0.16)
        transform: [
            Scale {
                origin.x: trail.width / 2
                origin.y: trail.height / 2
                xScale: 1 - trail.compression
                yScale: 1 - (root.wheel ? root.retreat * 0.045 : trail.compression)
            },
            Rotation {
                origin.x: trail.width / 2
                origin.y: trail.height / 2
                angle: root.wheel || root.closing ? 0 : -root.retreat * (root.birth ? root.inward : root.direction) * 7
            },
            Translate {
                x: root.wheel ? -root.direction * trail.width * trail.compression / 2 : root.closing ? 0 : -(root.birth ? root.inward : root.direction) * trail.width * root.retreat * 0.2
                y: root.wheel ? 0 : root.retreat * root.plugin.s(root.closing ? 18 : 10)
            }
        ]
        sourceComponent: StackTrail {
            plugin: root.plugin
            accent: trail.tint
            list: root.list
        }
    }

    // Only the blank card needs its own rim. It emerges behind the old stack
    // before its live empty-state illustration resolves above it.
    Rectangle {
        visible: root.moving && root.birth
        z: -1
        width: root.width
        height: root.height
        x: root.pageX
        y: root.pageY
        radius: root.plugin.s(16)
        color: Qt.tint(root.plugin.theme.base, Qt.alpha(root.accent, 0.08))
        border.color: Qt.alpha(root.accent, 0.42)
        opacity: 1 - root.blend
        rotation: root.pageAngle
        transform: Scale {
            origin.x: root.width / 2
            origin.y: root.height / 2
            xScale: root.pageScaleX
            yScale: root.pageScaleY
        }
    }
}
