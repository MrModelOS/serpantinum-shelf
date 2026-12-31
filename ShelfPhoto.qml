pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets

Item {
    id: root
    required property real radius
    property alias source: image.source
    property alias sourceSize: image.sourceSize
    property alias fillMode: image.fillMode
    readonly property bool ready: image.status === Image.Ready
    implicitWidth: image.implicitWidth
    implicitHeight: image.implicitHeight

    // ClippingRectangle uses a shader. The software scene graph can crop
    // the same image directly, and a missing thumbnail needs no mask at all.
    Loader {
        id: mask
        anchors.fill: parent
        active: root.ready && GraphicsInfo.api !== GraphicsInfo.Software
        sourceComponent: ClippingRectangle {
            radius: root.radius
            color: "transparent"
        }
    }
    Image {
        id: image
        parent: (mask.item as ClippingRectangle)?.contentItem ?? root
        anchors.fill: parent
        clip: !mask.item
        asynchronous: true
        autoTransform: true
        cache: false
    }
}
