pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var plugin
    required property var entry
    signal dragReleased(bool cancelled)

    property bool alternate: false
    property int direction: 1
    property real progress: 1
    readonly property Preview thumbnail: alternate ? second.thumbnail : first.thumbnail
    readonly property Preview outgoing: alternate ? first.thumbnail : second.thumbnail

    // Swap buffers before changing the cursor. The outgoing photo keeps its decoded
    // image, while the incoming Preview is immediately a clean native drag source.
    function begin(step) {
        flip.stop();
        direction = step;
        alternate = !alternate;
        progress = 0;
        flip.start();
    }
    function finish() {
        if (!flip.running)
            return;
        flip.stop();
        progress = 1;
        outgoing.items = [];
    }
    function loadCover() {
        thumbnail.items = entry ? [entry] : [];
    }
    Component.onCompleted: if (entry && !thumbnail.items.length)
        loadCover()
    onEntryChanged: if (thumbnail)
        loadCover()

    NumberAnimation {
        id: flip
        target: root
        property: "progress"
        to: 1
        duration: 180
        easing.type: Easing.InOutSine
        onFinished: root.outgoing.items = []
    }

    component Leaf: Item {
        id: leaf
        property alias thumbnail: face
        readonly property bool front: root.thumbnail === face
        // The two faces hinge in opposite directions and never show their backs.
        readonly property real fold: front ? root.progress - 1 : Math.min(1, root.progress * 1.4)
        visible: front || fold < 1
        z: front ? 0 : 1
        width: parent.width
        height: parent.height
        y: -root.direction * fold * height * 0.19
        opacity: front ? 1 + fold * 0.62 : 1 - fold
        transform: Rotation {
            origin.x: leaf.width / 2
            origin.y: leaf.height / 2
            axis {
                x: 1
                y: 0
                z: 0
            }
            angle: root.direction * leaf.fold * 84
        }
        Preview {
            id: face
            anchors.fill: parent
            plugin: root.plugin
            items: []
            function releaseDrag(cancelled) {
                if (leaf.front)
                    root.dragReleased(cancelled);
            }
        }
    }
    Leaf {
        id: first
    }
    Leaf {
        id: second
    }
}
