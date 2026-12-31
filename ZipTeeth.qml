pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: parcel
    required property var plugin
    required property color accent
    required property real closure
    readonly property var theme: plugin.theme
    readonly property real unit: width / 50
    readonly property real pullY: (35 - 27 * closure) * unit
    readonly property color metal: Qt.tint(theme.text, Qt.alpha(accent, 0.3))

    width: plugin.s(50)
    height: width
    radius: 10 * unit
    color: Qt.tint(theme.mantle, Qt.alpha(theme.yellow, 0.84))
    border.width: plugin.s(2)
    border.color: theme.mantle

    Rectangle {
        anchors.centerIn: parent
        width: 23 * parcel.unit
        height: parent.height - 4 * parcel.unit
        radius: 4 * parcel.unit
        color: parcel.theme.surface0

        Repeater {
            model: 15
            delegate: Rectangle {
                required property int index
                readonly property real level: (8 + index * 2.3) * parcel.unit
                // Stagger opposite teeth so they mesh just behind the slider.
                readonly property real gap: Math.max(0, Math.min(1, (parcel.pullY - level) / (10 * parcel.unit)))
                width: 6 * parcel.unit
                height: 1.8 * parcel.unit
                radius: height / 3
                x: (parent.width - width) / 2 + (index % 2 ? 1 : -1) * (2 + 5 * gap) * parcel.unit
                y: level - parent.y - height / 2
                color: parcel.metal
            }
        }
    }

    Rectangle {
        id: slider
        anchors.horizontalCenter: parent.horizontalCenter
        y: parcel.pullY - height / 2
        width: 14 * parcel.unit
        height: 10 * parcel.unit
        radius: 4 * parcel.unit
        color: parcel.metal
        border.width: parcel.plugin.s(1)
        border.color: parcel.theme.crust

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4 * parcel.unit
            width: 8 * parcel.unit
            height: 13 * parcel.unit
            radius: 3 * parcel.unit
            color: parcel.theme.mantle
            border.width: parcel.plugin.s(2)
            border.color: parcel.accent
            transformOrigin: Item.Top
            rotation: 18 * (1 - parcel.closure) - 50 * parcel.closure * (1 - parcel.closure)
        }
    }
}
