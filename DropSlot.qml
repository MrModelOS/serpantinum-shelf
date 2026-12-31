pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

Item {
    id: root
    required property var plugin
    required property color accent
    required property bool empty
    required property bool incoming
    required property point dropPoint
    readonly property var theme: plugin.theme
    property real opening: incoming ? 1 : 0
    property real stretch: incoming ? 1 : 0
    // Only the artwork follows the drag. The actual row and input region stay fixed.
    property real pullX: incoming ? Math.max(-1, Math.min(1, (dropPoint.x - width / 2) / Math.max(1, width / 2))) : 0
    property real pullY: incoming ? Math.max(-1, Math.min(1, (dropPoint.y - height / 2) / plugin.s(86))) : 0
    property real snap: incoming ? Math.max(0, 1 - Math.hypot(dropPoint.x - width / 2, dropPoint.y - height / 2) / plugin.s(144)) : 0
    Behavior on opening {
        NumberAnimation {
            duration: 215
            easing.type: Easing.OutCubic
        }
    }
    Behavior on stretch {
        SpringAnimation {
            spring: 4.5
            damping: 0.32
            epsilon: 0.005
        }
    }
    Behavior on pullX {
        NumberAnimation {
            duration: 105
            easing.type: Easing.OutCubic
        }
    }
    Behavior on pullY {
        NumberAnimation {
            duration: 105
            easing.type: Easing.OutCubic
        }
    }
    Behavior on snap {
        NumberAnimation {
            duration: 135
            easing.type: Easing.OutCubic
        }
    }

    enabled: false
    visible: empty || incoming
    clip: !empty
    Item {
        id: slot
        width: parent.width
        height: parent.height
        y: root.empty ? 0 : height * (1 - root.opening)
        opacity: root.empty ? 1 : root.opening

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - root.plugin.s(4) - (1 - root.opening) * root.plugin.s(30)
            height: parent.height - root.plugin.s(4)
            radius: root.plugin.s(12)
            color: Qt.alpha(root.accent, 0.055 + root.snap * 0.05)
            border.color: Qt.alpha(root.accent, 0.42 + root.snap * 0.36)
            border.width: root.plugin.s(1)
            opacity: root.opening
        }
        // A faint row skeleton sits exactly where the next card's title and detail will be.
        Column {
            visible: !root.empty
            x: root.plugin.s(60)
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.plugin.s(7)
            width: Math.max(0, parent.width - x - root.plugin.s(24))
            Rectangle {
                width: parent.width * (0.64 + 0.1 * root.snap)
                height: root.plugin.s(7)
                radius: height / 2
                color: Qt.alpha(root.accent, 0.32)
            }
            Rectangle {
                width: parent.width * 0.38
                height: root.plugin.s(5)
                radius: height / 2
                color: Qt.alpha(root.accent, 0.18)
            }
        }
        Column {
            y: root.empty ? (slot.height - height) / 2 - root.plugin.s(4) : (slot.height - pocket.height) / 2
            width: root.empty ? parent.width : root.plugin.s(60)
            spacing: root.plugin.s(5)
            PocketMark {
                id: pocket
                plugin: root.plugin
                accent: root.accent
                opening: root.opening
                stretch: root.stretch
                snap: root.snap
                anchors.horizontalCenter: parent.horizontalCenter
                scale: (root.empty ? 1 : 0.72) * (1 + root.snap * 0.08)
                rotation: 5 * root.pullX
                transform: Translate {
                    x: root.plugin.s(6) * root.pullX * (1 - root.snap)
                    y: root.plugin.s(4) * root.pullY * (1 - root.snap)
                }
            }
            PluginText {
                visible: root.empty
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.plugin.t(root.incoming ? "drop" : "empty")
                font.pixelSize: root.plugin.s(15)
                font.weight: Font.DemiBold
                color: root.incoming ? root.accent : root.theme.text
            }
            PluginText {
                visible: root.empty
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.plugin.t("hint")
                font.pixelSize: root.plugin.s(12)
                color: root.theme.subtext1
            }
        }
    }
}
