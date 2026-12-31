pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

Item {
    id: bar
    required property var plugin
    required property var screen
    required property color accent
    required property bool pinned
    required property bool incoming
    required property bool undoHere
    required property string status
    readonly property var shelf: plugin.main
    readonly property var theme: plugin.theme
    readonly property int count: shelf.entries.length
    readonly property bool multiple: shelf.stackCount > 1
    readonly property bool canClose: multiple && !count && (!shelf.archive.busy || shelf.archive.stackId !== shelf.activeId)
    readonly property bool showingUndo: undoHere && !incoming && !status
    signal pinRequested

    implicitHeight: plugin.s(multiple ? 64 : 32)

    // Keep scrolling local to the header; the rows below own their own wheel events.
    WheelHandler {
        enabled: bar.multiple && !bar.incoming && !bar.shelf.sending
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real delta: 0
        onActiveChanged: if (!active)
            delta = 0
        onWheel: event => {
            const step = event.angleDelta.y || event.angleDelta.x || event.pixelDelta.y * 3 || event.pixelDelta.x * 3;
            if (step * delta < 0)
                delta = 0;
            delta += step;
            if (Math.abs(delta) >= 120) {
                bar.shelf.switchBy(delta > 0 ? -1 : 1, true);
                delta %= 120;
            }
            event.accepted = true;
        }
    }

    Item {
        width: parent.width
        height: bar.plugin.s(32)
        PluginText {
            id: title
            readonly property string hint: bar.status ? "" : add.visible && add.isHoveredOrHighlighted ? add.Accessible.name : pin.visible && pin.isHoveredOrHighlighted ? pin.Accessible.name : close.visible && close.isHoveredOrHighlighted ? close.Accessible.name : ""
            visible: !bar.showingUndo || !!hint
            anchors.left: parent.left
            anchors.leftMargin: bar.plugin.s(10)
            anchors.right: tools.left
            anchors.rightMargin: bar.plugin.s(6) + (badge.visible ? badge.implicitWidth + bar.plugin.s(7) : 0)
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (hint)
                    return hint;
                if (bar.status)
                    return bar.plugin.t(bar.status);
                return bar.multiple ? bar.plugin.t("stack").replace("%1", bar.shelf.activeIndex + 1) : bar.plugin.t("title");
            }
            textFormat: Text.PlainText
            maximumLineCount: 1
            elide: Text.ElideRight
            font.pixelSize: bar.plugin.s(hint || bar.status ? 13 : 15)
            font.weight: Font.DemiBold
            color: hint || bar.status ? bar.accent : bar.theme.text
        }
        Rectangle {
            id: badge
            x: title.x + Math.min(title.contentWidth, title.width) + bar.plugin.s(7)
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.count > 0 && !bar.showingUndo && !title.hint && !bar.status
            implicitWidth: Math.max(height, amount.implicitWidth + bar.plugin.s(12))
            height: bar.plugin.s(20)
            radius: height / 2
            color: Qt.alpha(bar.accent, 0.16)
            PluginText {
                id: amount
                anchors.centerIn: parent
                text: bar.count
                font.pixelSize: bar.plugin.s(12)
                font.weight: Font.DemiBold
                color: bar.theme.text
            }
        }
        PluginButton {
            visible: bar.showingUndo && !title.hint
            anchors.verticalCenter: parent.verticalCenter
            icon: "󰕌"
            text: bar.plugin.t("undo")
            horizontalPadding: bar.plugin.s(9)
            textColor: bar.accent
            accentColor: bar.accent
            bgOpacity: isHoveredOrHighlighted ? 0.18 : 0.08
            onClicked: bar.shelf.undo()
        }
        Row {
            id: tools
            visible: !bar.incoming
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: bar.plugin.s(4)
            PluginButton {
                visible: bar.count > 0 && !bar.status && !title.hint
                horizontalPadding: bar.plugin.s(8)
                text: bar.shelf.selectedFiles.length ? bar.plugin.t("removeGroup").replace("%1", bar.shelf.selectedFiles.length) : bar.plugin.t("clear")
                textColor: isHoveredOrHighlighted ? bar.theme.red : bar.theme.subtext1
                accentColor: bar.theme.red
                bgOpacity: isHoveredOrHighlighted ? 0.1 : 0
                onClicked: bar.shelf.discard(bar.shelf.selectedFiles.length ? bar.shelf.selectedIds : null, bar.screen)
            }
            PluginIconButton {
                id: close
                visible: bar.canClose || (!bar.multiple && !bar.count && bar.showingUndo)
                icon: "󰅖"
                textColor: isHoveredOrHighlighted ? bar.theme.red : bar.theme.subtext1
                accentColor: bar.theme.red
                bgOpacity: isHoveredOrHighlighted ? 0.1 : 0
                Accessible.role: Accessible.Button
                Accessible.name: bar.plugin.t(bar.canClose ? "closeStack" : "dismiss")
                onClicked: {
                    if (bar.canClose)
                        bar.shelf.closeStack();
                    else
                        bar.shelf.dismissUndo();
                }
            }
            PluginIconButton {
                id: add
                icon: "󰐕"
                textColor: bar.accent
                accentColor: bar.accent
                bgOpacity: isHoveredOrHighlighted ? 0.2 : 0.09
                Accessible.role: Accessible.Button
                Accessible.name: bar.plugin.t("newStack")
                onClicked: bar.shelf.newStack()
            }
            PluginIconButton {
                id: pin
                // Leave the native button, focus target and click feedback in place.
                PluginIcon {
                    id: pinGlyph
                    property real depth: bar.pinned ? 1 : 0
                    readonly property real lift: 4 * depth * (1 - depth)
                    anchors.centerIn: parent
                    text: "󰐃"
                    color: pin.textColor
                    font.pixelSize: pin.iconFontSize
                    rotation: 22 * (1 - depth) - 13 * lift
                    scale: 1 + 0.1 * lift - 0.07 * depth
                    transform: Translate {
                        x: bar.plugin.s(2) * (1 - pinGlyph.depth)
                        y: bar.plugin.s(1) * pinGlyph.depth - bar.plugin.s(4) * pinGlyph.lift
                    }
                    Behavior on depth {
                        NumberAnimation {
                            duration: 285
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.65
                        }
                    }
                    Accessible.ignored: true
                }
                textColor: bar.pinned ? bar.accent : bar.theme.subtext1
                accentColor: bar.pinned ? bar.accent : bar.theme.text
                bgOpacity: bar.pinned ? 0.18 : isHoveredOrHighlighted ? 0.08 : 0
                Accessible.role: Accessible.Button
                Accessible.name: bar.plugin.t(bar.pinned ? "unpin" : "pin")
                onClicked: bar.pinRequested()
            }
        }
    }

    Item {
        visible: bar.multiple
        width: parent.width
        height: bar.plugin.s(28)
        anchors.bottom: parent.bottom
        PluginIconButton {
            id: previous
            size: parent.height
            icon: "󰅁"
            textColor: isHoveredOrHighlighted ? bar.accent : bar.theme.subtext1
            accentColor: bar.accent
            bgOpacity: isHoveredOrHighlighted ? 0.12 : 0
            Accessible.role: Accessible.Button
            Accessible.name: bar.plugin.t("previousStack")
            onClicked: bar.shelf.switchBy(-1)
        }
        Rectangle {
            id: strip
            readonly property int slots: Math.min(5, bar.shelf.stackCount)
            readonly property int first: Math.max(0, Math.min(bar.shelf.activeIndex - 2, bar.shelf.stackCount - slots))
            readonly property real cell: (width - 2 * padding) / slots
            readonly property int padding: bar.plugin.s(2)
            anchors.left: previous.right
            anchors.right: next.left
            anchors.margins: bar.plugin.s(4)
            height: parent.height
            radius: height / 2
            color: bar.theme.surface0
            clip: true

            // Save actual edges (including a half-finished stretch) before the
            // model changes. Slot numbers alone don't survive a viewport shift.
            property real oldLeft
            property real oldRight
            property int oldSlots: 1
            property int oldFirst
            property int removed: -1
            property int direction: 1
            property real lead: 0
            property real follow: 0
            Connections {
                target: bar.shelf
                enabled: bar.visible
                function onStackLeaving(kind, direction) {
                    const left = indicator.x;
                    const right = left + indicator.width;
                    strip.oldLeft = left;
                    strip.oldRight = right;
                    strip.oldSlots = strip.slots;
                    strip.oldFirst = strip.first;
                    strip.removed = kind === "close" ? bar.shelf.activeIndex : -1;
                    strip.direction = direction;
                    glide.restart();
                }
            }
            ParallelAnimation {
                id: glide
                NumberAnimation {
                    target: strip
                    property: "lead"
                    from: 1
                    to: 0
                    duration: 200
                    easing.type: Easing.OutBack
                    easing.overshoot: 0.85
                }
                NumberAnimation {
                    target: strip
                    property: "follow"
                    from: 1
                    to: 0
                    duration: 310
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.3
                }
            }
            Rectangle {
                id: indicator
                readonly property real goal: strip.padding + (bar.shelf.activeIndex - strip.first) * strip.cell
                readonly property real distance: goal + (strip.cell - strip.oldLeft - strip.oldRight) / 2
                readonly property bool forward: Math.abs(distance) < 0.5 ? strip.direction > 0 : distance > 0
                // When the fifth slot scrolls under a centered selection, let
                // the leading edge reach for the arriving tab and spring back.
                readonly property real reach: Math.max(0, strip.cell - Math.abs(distance)) * Math.max(0, strip.follow) * (1 - strip.follow)
                x: Math.max(strip.padding, goal + (strip.oldLeft - goal) * (forward ? strip.follow : strip.lead) - (forward ? 0 : reach))
                y: strip.padding
                width: Math.min(strip.width - strip.padding, goal + strip.cell + (strip.oldRight - goal - strip.cell) * (forward ? strip.lead : strip.follow) + (forward ? reach : 0)) - x
                height: parent.height - 2 * y
                radius: height / 2
                color: Qt.alpha(bar.accent, 0.18)
            }
            Repeater {
                model: strip.slots
                Item {
                    id: tab
                    required property int index
                    readonly property int position: strip.first + index
                    readonly property bool current: position === bar.shelf.activeIndex
                    readonly property var stack: bar.shelf.stacks[position]
                    x: strip.padding + index * width
                    width: strip.cell
                    height: strip.height
                    Row {
                        // Only the labels glide; tap targets always address the live deck.
                        readonly property int oldPosition: tab.position + (strip.removed >= 0 && tab.position >= strip.removed ? 1 : 0)
                        readonly property int oldSlot: oldPosition - strip.oldFirst
                        readonly property bool entering: oldSlot < 0 || oldSlot >= strip.oldSlots
                        readonly property real oldCell: (strip.width - 2 * strip.padding) / strip.oldSlots
                        readonly property real travel: (oldSlot + 0.5) * oldCell - (tab.index + 0.5) * strip.cell
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: Math.max(-strip.width, Math.min(strip.width, travel)) * strip.follow
                        opacity: entering ? 1 - Math.max(0, strip.follow) : 1
                        scale: entering ? 1 - 0.35 * strip.follow : 1
                        spacing: bar.plugin.s(5)
                        PluginText {
                            text: tab.position + 1
                            color: tab.current || over.hovered ? bar.accent : bar.theme.subtext1
                            font.pixelSize: bar.plugin.s(12)
                            font.weight: tab.current ? Font.Bold : Font.Medium
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: bar.plugin.s(5)
                            height: width
                            radius: width / 2
                            visible: !!tab.stack && tab.stack.entries.length > 0
                            color: tab.current ? bar.accent : bar.theme.subtext0
                        }
                    }
                    HoverHandler {
                        id: over
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: bar.shelf.switchTo(tab.position)
                    }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: bar.plugin.t("stack").replace("%1", position + 1)
                    Accessible.selected: current
                    Accessible.onPressAction: bar.shelf.switchTo(position)
                }
            }
        }
        PluginIconButton {
            id: next
            anchors.right: parent.right
            size: parent.height
            icon: "󰅂"
            textColor: isHoveredOrHighlighted ? bar.accent : bar.theme.subtext1
            accentColor: bar.accent
            bgOpacity: isHoveredOrHighlighted ? 0.12 : 0
            Accessible.role: Accessible.Button
            Accessible.name: bar.plugin.t("nextStack")
            onClicked: bar.shelf.switchBy(1)
        }
    }
}
