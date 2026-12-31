pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var plugin
    required property color accent
    required property real opening
    required property real stretch
    property real snap: 0
    readonly property var theme: plugin.theme
    implicitWidth: plugin.s(56)
    implicitHeight: plugin.s(48)

    Repeater {
        model: 2
        Rectangle {
            required property int index
            readonly property int side: index ? 1 : -1
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: side * (root.plugin.s(5) + root.plugin.s(4) * root.stretch)
            y: root.plugin.s(index ? 6 : 2) - root.plugin.s(index ? 5 : 3) * root.stretch
            width: root.plugin.s(27)
            height: root.plugin.s(32)
            radius: root.plugin.s(5)
            color: index ? root.accent : root.theme.blue
            rotation: side * (7 + 10 * root.stretch + 4 * root.snap)
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: parent.width + root.plugin.s(6) * root.stretch
        height: root.plugin.s(24) - root.plugin.s(3) * root.stretch
        radius: root.plugin.s(8)
        color: root.theme.surface0
        border.color: root.theme.base
        border.width: root.plugin.s(2)
        Rectangle {
            anchors.centerIn: parent
            width: root.plugin.s(15)
            height: root.plugin.s(3)
            radius: height / 2
            color: Qt.tint(root.theme.subtext1, Qt.alpha(root.accent, root.opening))
            Rectangle {
                anchors.centerIn: parent
                width: parent.height
                height: root.plugin.s(12) * root.opening
                radius: width / 2
                color: parent.color
            }
        }
    }
}
