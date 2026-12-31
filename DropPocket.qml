pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

Item {
    id: root
    required property var plugin
    required property var parcel
    required property real opening
    required property real capture
    property point releasePoint
    readonly property var theme: plugin.theme
    readonly property color ink: theme.mauve
    readonly property color backing: Qt.tint(theme.base, Qt.alpha(ink, 0.24))
    readonly property real closeProgress: Math.max(0, Math.min(1, (capture - 0.53) / 0.47))
    readonly property real hinge: opening * (1 - closeProgress * closeProgress * (3 - 2 * closeProgress))
    readonly property real approach: Math.max(0, 1 - capture / 0.38)
    readonly property real fall: Math.max(0, (capture - 0.38) / 0.62)

    // A tab and a recessed opening pivot away from the front flap.
    Item {
        id: back
        anchors.fill: parent
        transform: Rotation {
            origin.x: back.width / 2
            origin.y: back.height
            axis.x: 1
            axis.y: 0
            axis.z: 0
            angle: -15 * root.hinge
        }
        Rectangle {
            x: root.plugin.s(6)
            width: Math.min(parent.width - 2 * x, label.implicitWidth + root.plugin.s(32))
            height: root.plugin.s(42)
            radius: root.plugin.s(13)
            color: root.backing
            PluginText {
                id: label
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.plugin.s(5)
                color: root.theme.text
                text: root.plugin.t("stack").replace("%1", root.plugin.main ? root.plugin.main.activeIndex + 1 : "")
                font.pixelSize: root.plugin.s(13)
                font.weight: Font.DemiBold
            }
        }
        Rectangle {
            y: root.plugin.s(22)
            width: parent.width
            height: parent.height - y
            radius: root.plugin.s(20)
            color: root.backing
            Rectangle {
                anchors.fill: parent
                anchors.margins: root.plugin.s(6)
                radius: root.plugin.s(15)
                color: root.theme.mantle
            }
        }
    }

    // No MIME data is read on hover. A paper insert lifts out of the slot
    // until the real thumbnail can take its place on a successful copy.
    Rectangle {
        id: insert
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height * (0.57 - 0.30 * root.hinge)
        width: root.plugin.s(42)
        height: root.plugin.s(52)
        radius: root.plugin.s(8)
        color: root.ink
        rotation: -7 * root.hinge
        opacity: root.approach
        Column {
            x: root.plugin.s(9)
            y: root.plugin.s(11)
            spacing: root.plugin.s(5)
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: root.plugin.s(index === 2 ? 15 : 24)
                    height: root.plugin.s(3)
                    radius: height / 2
                    color: Qt.alpha(root.theme.base, 0.55)
                }
            }
        }
    }

    Preview {
        id: fallingFile
        plugin: root.plugin
        items: root.parcel ? [root.parcel] : []
        visible: !!root.parcel && root.capture < 1
        width: root.plugin.s(44)
        height: width
        // First lift from the release point, then pass behind the lip at
        // the apex. Clamp the local offset for drops mid-summon at tiny scale.
        readonly property real lift: root.approach * root.approach
        readonly property real descent: root.fall * root.fall
        readonly property real fromX: Math.max(0, Math.min(root.width, root.releasePoint.x))
        readonly property real fromY: Math.max(0, Math.min(root.height, root.releasePoint.y))
        x: root.width / 2 + (fromX - root.width / 2) * lift - width / 2
        y: root.height * (0.36 + 0.36 * descent) + (fromY - root.height * 0.36) * lift - height / 2
        z: root.approach > 0 ? 2 : 0
        rotation: -9 * (1 - lift) * (1 - descent)
        scale: 1 + 0.14 * lift - 0.30 * descent
    }

    Rectangle {
        id: flap
        z: 1
        anchors.bottom: parent.bottom
        width: parent.width
        height: parent.height * 0.56
        radius: root.plugin.s(19)
        color: Qt.tint(root.theme.base, Qt.alpha(root.ink, 0.17))
        border.width: root.plugin.s(2)
        border.color: root.ink
        transform: Rotation {
            origin.x: flap.width / 2
            origin.y: flap.height
            axis.x: 1
            axis.y: 0
            axis.z: 0
            angle: 52 * root.hinge
        }
    }
    PluginText {
        z: 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.plugin.s(12)
        text: root.plugin.t("shakeHint")
        color: root.theme.text
        font.pixelSize: root.plugin.s(14)
        font.weight: Font.DemiBold
        opacity: root.approach
    }
}
