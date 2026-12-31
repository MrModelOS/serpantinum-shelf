pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

Item {
    id: root
    required property int value
    required property color ink
    required property int pixelSize
    property int direction: 0
    property bool badge: false
    property int last: -1
    property string previous: ""
    property string current: ""
    property int travel: 1
    property real roll: 1

    implicitWidth: strip.implicitWidth
    implicitHeight: strip.implicitHeight
    clip: true

    // Only the wheels that changed turn. Match digits from the units end on carries.
    function updateNumber() {
        const next = badge && value > 99 ? "99+" : String(value);
        if (next === current)
            return;
        travel = direction || (value > last ? 1 : -1);
        last = value;
        previous = current;
        current = next;
        if (previous)
            spin.restart();
    }
    onValueChanged: if (visible)
        updateNumber()
    onVisibleChanged: {
        if (visible)
            updateNumber();
        else if (spin.running)
            spin.complete();
    }
    Component.onCompleted: updateNumber()

    NumberAnimation {
        id: spin
        target: root
        property: "roll"
        from: 0
        to: 1
        duration: 205
        easing.type: Easing.OutCubic
        onFinished: root.previous = ""
    }

    component Digit: PluginText {
        anchors.horizontalCenter: parent.horizontalCenter
        font.pixelSize: root.pixelSize
        font.weight: root.badge ? Font.Bold : Font.DemiBold
        font.features: ({
                "tnum": 1
            })
        color: root.ink
    }
    Row {
        id: strip
        layoutDirection: Qt.RightToLeft
        Repeater {
            model: Math.max(root.current.length, root.previous.length)
            delegate: Item {
                id: drum
                required property int index
                readonly property real progress: now.text === before.text ? 1 : root.roll
                width: before.implicitWidth * (1 - progress) + now.implicitWidth * progress
                height: Math.max(before.implicitHeight, now.implicitHeight)
                Digit {
                    id: before
                    visible: drum.progress < 1
                    text: root.previous.charAt(root.previous.length - 1 - drum.index)
                    y: -root.travel * drum.progress * drum.height
                }
                Digit {
                    id: now
                    text: root.current.charAt(root.current.length - 1 - drum.index)
                    y: root.travel * (1 - drum.progress) * drum.height
                }
            }
        }
    }
}
