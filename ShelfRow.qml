pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.sdk

Item {
    id: row
    required property var plugin
    required property var items
    readonly property var shelf: plugin.main
    readonly property var theme: plugin.theme
    property color accent: theme.mauve
    property bool group: false
    property bool receiving: false
    property bool onLeftEdge: false
    property real reveal: 1
    property int rank: 0
    readonly property var entry: items && items[0] || null
    readonly property bool hovered: hover.hovered
    readonly property bool highlighted: hovered || more.hovered || removeButton.hovered
    readonly property bool pressed: tap.pressed || context.pressed || handle.active
    readonly property bool selectable: !group && entry?.kind === "file" && shelf.files.length > 1
    readonly property bool selected: selectable && shelf.selectedIds.has(entry.id)
    readonly property bool choosing: shelf.selectedFiles.length > 0
    readonly property bool inspecting: !!entry && !group && hovered && !pressed && hover.point.position.x <= thumb.x + thumb.width
    readonly property alias thumbnail: thumb
    signal dragRequested(var selection, Item thumbnail, var gesture)
    signal removeRequested(int id)
    signal actionsRequested(point where)

    enabled: !!entry
    implicitHeight: plugin.s(group ? 82 : 56)
    z: lift > 0 || recoil !== 0 ? 2 : 1

    // The host's clock runs in both directions. Scrolling a fully open shelf
    // changes ranks without replaying the reveal on recycled delegates.
    readonly property int edgeSign: onLeftEdge ? -1 : 1
    readonly property real curtain: {
        const t = Math.max(0, Math.min(1, (reveal - 0.4 - 0.05 * Math.min(6, rank)) / 0.3));
        return 1 - t * t * (3 - 2 * t);
    }

    property string motion: ""
    property real travel: 1
    readonly property real toss: motion === "toss" ? 1 - travel : 0
    readonly property real impact: motion === "impact" ? Math.sin(3 * Math.PI * travel) * (1 - travel) * (1 - travel) : 0
    readonly property real knock: motion === "duplicate" ? Math.sin(4 * Math.PI * travel) * (1 - 0.55 * travel) : 0
    // RowRewind drives this same path forwards on the departing visual.
    property real rewind: motion === "restore" ? 1 - travel : 0

    function animateEntry(kind, delayMs) {
        arrival.stop();
        motion = kind;
        travel = 0;
        lag.duration = delayMs;
        arrival.start();
    }

    SequentialAnimation {
        id: arrival
        PauseAnimation {
            id: lag
        }
        NumberAnimation {
            target: row
            property: "travel"
            to: 1
            duration: row.motion === "restore" ? 260 : row.motion === "duplicate" ? 340 : 320
            easing.type: row.motion === "toss" ? Easing.OutBack : row.motion === "restore" ? Easing.OutQuad : Easing.Linear
            easing.overshoot: 1.4
        }
        onFinished: row.motion = ""
    }

    property bool pickedUp: false
    property real lift: pickedUp ? 1 : 0
    property real recoil: 0
    Behavior on lift {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }
    NumberAnimation {
        id: returnHome
        target: row
        property: "recoil"
        from: 1
        to: 0
        duration: 260
        easing.type: Easing.OutBack
        easing.overshoot: 1.7
    }

    function resetMotion() {
        arrival.stop();
        motion = "";
        returnHome.stop();
        recoil = 0;
        pickedUp = false;
    }

    onEntryChanged: if (motion || pickedUp || recoil !== 0)
        resetMotion()
    onRevealChanged: if (reveal <= 0)
        resetMotion()

    // Only the artwork moves. Gesture coordinates, hover bounds and control
    // hit targets stay in the original slot, including during native drags.
    Rectangle {
        id: card
        width: row.width
        height: row.height
        x: row.edgeSign * (row.plugin.s(24 + 2 * row.rank) * row.curtain + width * row.rewind - row.plugin.s(32) * row.toss + row.plugin.s(5) * row.knock - row.plugin.s(18) * row.recoil)
        y: -row.plugin.s(6 + 3 * row.rank) * row.curtain - row.plugin.s(18) * row.toss - row.plugin.s(9) * row.impact - row.plugin.s(3) * row.lift - row.plugin.s(8) * (row.recoil + row.rewind)
        scale: 1 - 0.075 * row.curtain - 0.16 * row.rewind + 0.07 * row.toss + 0.018 * row.lift + 0.025 * row.recoil
        rotation: row.edgeSign * (7 * row.rewind - 6 * row.toss + 1.4 * row.knock - 2.5 * row.recoil)
        opacity: (1 - row.curtain) * (1 - row.rewind * row.rewind) * (1 - Math.max(0, row.toss))
        radius: row.plugin.s(row.group ? 16 : 12)
        color: row.group ? Qt.alpha(row.accent, row.pressed || row.receiving ? 0.16 : row.highlighted ? 0.13 : 0.075) : row.selected ? Qt.alpha(row.accent, row.pressed ? 0.22 : row.highlighted ? 0.18 : 0.12) : Qt.alpha(row.theme.text, row.pressed ? 0.1 : row.highlighted ? 0.06 : 0)
        Behavior on color {
            ColorAnimation {
                duration: 100
            }
        }

        Loader {
            z: -1
            anchors.fill: parent
            opacity: Math.max(row.lift, row.recoil, row.rewind > 0 ? 1 : 0)
            active: opacity > 0
            sourceComponent: Rectangle {
                radius: card.radius
                color: row.theme.base
                RectangularShadow {
                    z: -1
                    anchors.fill: parent
                    radius: card.radius
                    blur: row.plugin.s(10)
                    offset: Qt.vector2d(0, row.plugin.s(5))
                    color: Qt.alpha(row.theme.crust, 0.55)
                }
            }
        }

        Preview {
            id: thumb
            plugin: row.plugin
            items: row.items
            stack: row.group
            spread: row.highlighted || row.receiving
            anchors.left: parent.left
            anchors.leftMargin: row.plugin.s(row.group ? 5 : 10)
            anchors.verticalCenter: parent.verticalCenter
            width: row.plugin.s(row.group ? 120 : 38)
            height: row.plugin.s(row.group ? 70 : 38)
            // Lift the fan progressively as the pointer moves from the label to the covers.
            readonly property real approach: {
                if (row.receiving)
                    return 1;
                if (!row.hovered)
                    return 0;
                if (!row.group)
                    return row.inspecting ? 1 : 0;
                return Math.max(0, 1 - Math.abs(hover.point.position.x - x - width / 2) / width);
            }
            property real hoverScale: row.pressed ? 0.96 : 1 + 0.05 * approach
            Behavior on hoverScale {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }
            scale: hoverScale + 0.125 * row.lift + 0.08 * row.recoil
            rotation: -row.edgeSign * 5 * row.recoil
            transform: Translate {
                x: -row.edgeSign * row.plugin.s(22) * row.recoil
            }

            function releaseDrag(cancelled) {
                if (!row.pickedUp)
                    return;
                row.pickedUp = false;
                if (cancelled)
                    returnHome.restart();
            }
        }
        Rectangle {
            anchors.right: thumb.right
            anchors.bottom: thumb.bottom
            anchors.margins: -row.plugin.s(4)
            width: row.plugin.s(18)
            height: width
            radius: width / 2
            visible: row.selectable && (row.selected || row.highlighted || row.choosing)
            color: row.selected ? row.accent : row.theme.base
            border.color: row.selected ? row.theme.base : row.theme.subtext0
            border.width: row.plugin.s(2)
            PluginIcon {
                visible: row.selected
                anchors.centerIn: parent
                text: "󰄬"
                color: row.theme.base
                font.pixelSize: row.plugin.s(13)
            }
        }

        Column {
            anchors.left: thumb.right
            anchors.leftMargin: row.plugin.s(12)
            anchors.right: parent.right
            anchors.rightMargin: controls.width + row.plugin.s(6) + row.plugin.s(4)
            anchors.verticalCenter: parent.verticalCenter
            spacing: row.plugin.s(3)
            PluginText {
                width: parent.width
                text: {
                    if (!row.entry)
                        return "";
                    if (!row.group)
                        return row.entry.title || row.plugin.t("image");
                    if (!row.choosing)
                        return row.shelf.fileCount(row.items.length);
                    return row.plugin.t("selected").replace("%1", row.items.length).replace("%2", row.shelf.files.length);
                }
                font.pixelSize: row.plugin.s(row.group ? 17 : 13)
                font.weight: row.group ? Font.DemiBold : Font.Medium
                maximumLineCount: 1
                textFormat: Text.PlainText
                elide: !row.group && row.entry?.kind === "file" ? Text.ElideMiddle : Text.ElideRight
            }
            PluginText {
                width: parent.width
                text: {
                    if (!row.entry)
                        return "";
                    if (row.group)
                        return row.plugin.t(row.choosing ? "deselect" : "group");
                    if (row.selectable && row.hovered && !row.choosing)
                        return row.plugin.t("select");
                    if (row.entry.kind === "file")
                        return row.entry.detail.split("/").pop() || "/";
                    return row.entry.detail || row.plugin.t(row.entry.kind);
                }
                font.pixelSize: row.plugin.s(row.group ? 12 : 11)
                font.underline: row.group && row.choosing && row.hovered
                color: row.group ? row.accent : row.theme.subtext1
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: !row.group && row.entry?.kind === "file" ? Text.ElideLeft : Text.ElideRight
            }
        }
    }

    // A completed ZIP can replace the group under a held button, even when
    // the first file stays the same. Invalidate the press and any pending grab.
    QtObject {
        id: capture
        readonly property var selection: row.selected ? row.shelf.bundle : row.items
        property int generation: 0
        readonly property bool active: handle.active && tap.samePress && row.pickedUp
        onSelectionChanged: {
            ++generation;
            if (row.pickedUp)
                row.resetMotion();
        }
    }
    component RowTap: TapHandler {
        property int pressedGeneration: -1
        readonly property bool samePress: pressedGeneration === capture.generation
        onPressedChanged: if (pressed)
            pressedGeneration = capture.generation
    }
    RowTap {
        id: context
        acceptedButtons: Qt.RightButton
        onTapped: point => {
            if (samePress)
                row.actionsRequested(point.position);
        }
    }
    Item {
        anchors.fill: parent
        anchors.rightMargin: controls.width + row.plugin.s(6)
        HoverHandler {
            id: hover
            enabled: row.enabled
            cursorShape: Qt.OpenHandCursor
        }
        RowTap {
            id: tap
            acceptedButtons: Qt.LeftButton
            onTapped: {
                if (!samePress)
                    return;
                if (row.group && row.choosing)
                    row.shelf.clearSelection();
                else if (row.selectable)
                    row.shelf.toggle(row.entry.id);
            }
        }
        DragHandler {
            id: handle
            target: null
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.ClosedHandCursor
            onActiveChanged: {
                if (active && tap.samePress && row.entry && !row.shelf.sending) {
                    row.resetMotion();
                    row.pickedUp = true;
                    row.dragRequested(capture.selection, thumb, capture);
                } else if (!active && !row.shelf.sending) {
                    // A fast release can beat grabToImage; no native finish follows.
                    thumb.releaseDrag(false);
                }
            }
        }
    }
    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: row.plugin.s(6)
        anchors.verticalCenter: parent.verticalCenter
        RowButton {
            id: more
            icon: "󰇘"
            tint: row.accent
            Accessible.name: row.plugin.t("actions")
            onClicked: row.actionsRequested(more.mapToItem(row, width / 2, height / 2))
        }
        RowButton {
            id: removeButton
            visible: !row.group
            icon: "󰅖"
            tint: row.theme.red
            Accessible.name: row.plugin.t("remove")
            onClicked: if (row.entry)
                row.removeRequested(row.entry.id)
        }
    }

    component RowButton: Item {
        id: button
        required property string icon
        required property color tint
        readonly property bool hovered: buttonHover.hovered
        signal clicked

        width: row.plugin.s(30)
        height: width
        Rectangle {
            parent: card
            visible: button.visible
            x: controls.x + button.x
            y: controls.y + button.y
            width: button.width
            height: button.height
            radius: width / 2
            color: Qt.alpha(button.tint, buttonTap.pressed ? 0.22 : button.hovered ? 0.13 : 0)
            Behavior on color {
                ColorAnimation {
                    duration: 100
                }
            }
            PluginIcon {
                anchors.centerIn: parent
                text: button.icon
                font.pixelSize: row.plugin.s(15)
                color: button.hovered || row.group ? button.tint : row.theme.subtext1
                opacity: row.highlighted ? 1 : row.group ? 0.8 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 100
                    }
                }
            }
        }
        HoverHandler {
            id: buttonHover
            enabled: button.enabled
            cursorShape: Qt.PointingHandCursor
        }
        RowTap {
            id: buttonTap
            acceptedButtons: Qt.LeftButton
            onTapped: if (samePress)
                button.clicked()
        }
        Accessible.role: Accessible.Button
        Accessible.ignored: !button.enabled
        Accessible.onPressAction: button.clicked()
    }
}
