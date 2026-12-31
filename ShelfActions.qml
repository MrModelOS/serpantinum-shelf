pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.sdk

Item {
    id: root
    required property var plugin
    required property var screen
    property color accent: plugin.theme.mauve
    readonly property var theme: plugin.theme
    readonly property var shelf: plugin.main
    readonly property bool opened: subject !== null
    property var subject: null
    readonly property string kind: !opened ? "" : subject.group ? "group" : subject.items[0].kind
    readonly property bool file: kind === "file" && /^file:\/\/(?:localhost)?\//i.test(subject.items[0].value)
    readonly property bool group: kind === "group"
    readonly property bool link: kind === "link" && /^https?:\/\/[^/?#\s]+(?:[/?#]\S*)?$/i.test(subject.items[0].value)

    // Store the touch in the hit box's parent space: fitting a tall menu can
    // move the whole box, especially after switching to a shorter stack.
    property point source
    readonly property real originX: Math.max(0, Math.min(width, source.x - parent.x - x))
    readonly property real originY: Math.max(0, Math.min(height, source.y - parent.y - y))
    property real bloom: 1
    property bool showCopy: false

    z: 10
    visible: opened || showCopy
    implicitHeight: menu.height + plugin.s(20)

    function openFor(row, where) {
        close();
        source = row.mapToItem(parent.parent, where.x, where.y);
        // Keep the action targets independent of ListView delegate recycling.
        const items = row.items;
        subject = {
            items,
            group: row.group,
            packItems: !row.group && shelf.selectedIds.has(items[0].id) ? shelf.selectedFiles : items
        };
        content.forceLayout();
        unfold.start();
    }

    function close() {
        unfold.stop();
        confirmCopy.stop();
        showCopy = false;
        mark.check = 0;
        receipt.fade = 1;
        subject = null;
    }

    NumberAnimation {
        id: unfold
        target: root
        property: "bloom"
        from: 0.055
        to: 1
        duration: 235
        easing.type: Easing.OutCubic
    }

    Connections {
        target: root.shelf
        function onSelectedIdsChanged() {
            root.close();
        }
    }

    // Decode the path only, once. A display title or an undecodable URI is not a filesystem path.
    function localPath(item) {
        const match = /^file:\/\/(?:localhost)?(\/[^?#]*)/i.exec(item.value);
        if (!match)
            return "";
        try {
            const path = decodeURIComponent(match[1]);
            return path.includes("\0") ? "" : path;
        } catch (error) {
            return "";
        }
    }

    ClipboardWrite {
        id: clipboard
        plugin: root.plugin
        onCopied: if (root.showCopy)
            confirmCopy.start()
        onFailed: key => {
            root.showCopy = false;
            root.shelf.feedback(key);
        }
    }

    function copy(text) {
        showCopy = clipboard.canRun;
        clipboard.copy(text);
    }

    function activate(key) {
        if (!opened)
            return;
        const current = subject;
        const items = current.items;
        if (key === copyAction.actionKey)
            source = mark.mapToItem(parent.parent, mark.width / 2, mark.height / 2);
        close();
        switch (key) {
        case "openFile":
        case "openLink":
            plugin.openUrl(items[0].value);
            break;
        case "showInSki":
            {
                const path = localPath(items[0]);
                if (!path)
                    shelf.feedback("failedAction");
                else if (!plugin.permissions.has("exec") || !plugin.exec(["ski", path], code => {
                    if (code !== 0)
                        shelf.feedback(code === -1 ? "skiMissing" : "failedAction");
                }))
                    shelf.feedback("noAccess");
                break;
            }
        case "copyPath":
        case "copyPaths":
            {
                const paths = items.map(localPath);
                if (paths.includes(""))
                    shelf.feedback("failedAction");
                else
                    copy(paths.join("\n"));
                break;
            }
        case "copyText":
        case "copyLink":
            copy(items[0].value);
            break;
        case "createZip":
            shelf.archive.pack(current.packItems, shelf.activeId);
            break;
        case "remove":
            shelf.discard(new Set(items.map(item => item.id)), root.screen);
            break;
        }
    }

    MouseArea {
        visible: root.opened
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        preventStealing: true
        onWheel: wheel => wheel.accepted = true
        onClicked: mouse => {
            if (!menu.contains(menu.mapFromItem(root, mouse.x, mouse.y)))
                root.close();
        }
    }

    Rectangle {
        id: menu
        visible: root.opened
        // Grow horizontally just ahead of the vertical fold. Interpolating
        // both edges from the press keeps the whole surface inside the mask.
        readonly property real spread: root.bloom * (0.55 + 0.45 * root.bloom)
        width: Math.min(root.plugin.s(268), parent.width)
        height: content.implicitHeight + root.plugin.s(14)
        x: (1 - root.bloom) * root.originX + root.bloom * Math.round((parent.width - width) / 2)
        y: (1 - spread) * root.originY + spread * Math.max(0, Math.round((parent.height - height) / 2))
        transform: Scale {
            xScale: root.bloom
            yScale: menu.spread * Math.min(1, root.height / menu.height)
        }
        opacity: Math.min(1, root.bloom * 3)
        radius: root.plugin.s(16) + (1 - root.bloom) * Math.min(width, height) * 0.36
        color: Qt.tint(root.theme.mantle, Qt.alpha(root.accent, 0.4 * (1 - root.bloom)))
        border.color: root.theme.surface1
        Accessible.role: Accessible.PopupMenu
        Accessible.name: root.plugin.t("actions")

        RectangularShadow {
            z: -1
            anchors.fill: parent
            radius: menu.radius
            blur: root.plugin.s(22)
            offset: Qt.vector2d(0, root.plugin.s(4))
            color: Qt.alpha(root.theme.crust, 0.72)
        }

        Column {
            id: content
            opacity: Math.max(0, Math.min(1, (root.bloom - 0.35) * 1.8))
            anchors.centerIn: parent
            width: parent.width - root.plugin.s(14)
            Item {
                width: parent.width
                height: root.plugin.s(34)
                PluginText {
                    anchors.left: parent.left
                    anchors.leftMargin: root.plugin.s(10)
                    anchors.right: dismiss.left
                    anchors.rightMargin: root.plugin.s(6)
                    anchors.verticalCenter: parent.verticalCenter
                    text: !root.opened ? "" : root.group ? root.shelf.fileCount(root.subject.items.length) : root.subject.items[0].title || root.plugin.t(root.kind)
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: root.file ? Text.ElideMiddle : Text.ElideRight
                    font.pixelSize: root.plugin.s(12)
                    font.weight: Font.DemiBold
                    color: root.accent
                }
                PluginIconButton {
                    id: dismiss
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    size: root.plugin.s(28)
                    icon: "󰅖"
                    textColor: root.theme.subtext1
                    Accessible.name: root.plugin.t("dismiss")
                    onClicked: root.close()
                }
            }
            Action {
                visible: root.file || root.link
                actionKey: root.file ? "openFile" : "openLink"
                glyph: "󰏌"
            }
            Action {
                visible: root.file && root.plugin.permissions.has("exec")
                actionKey: "showInSki"
                glyph: "󰉋"
            }
            Action {
                id: copyAction
                visible: clipboard.allowed && (root.file || root.group || root.link || root.kind === "text")
                actionKey: root.file ? "copyPath" : root.group ? "copyPaths" : root.link ? "copyLink" : "copyText"
            }
            Action {
                id: zipAction
                visible: (root.file || root.group) && root.shelf.archive.canRun
                enabled: !root.shelf.archive.busy
                actionKey: enabled ? "createZip" : "packing"
                glyph: "󰀼"
                count: enabled && root.opened ? root.subject.packItems.length : 0
            }
            Item {
                visible: root.file || root.link || copyAction.visible || zipAction.visible
                width: parent.width
                height: root.plugin.s(9)
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - root.plugin.s(16)
                    height: 1
                    color: root.theme.surface1
                }
            }
            Action {
                actionKey: "remove"
                glyph: "󰍶"
            }
        }
    }

    // Release the menu and its input mask immediately. Only the glyph stays
    // behind, on a small plate which never grabs the next press.
    TapHandler {
        enabled: root.showCopy
        acceptedButtons: Qt.AllButtons
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: if (pressed)
            root.close()
    }
    Rectangle {
        id: receipt
        property real fade: 1
        visible: root.showCopy
        width: root.plugin.s(34)
        height: width
        x: Math.max(0, Math.min(root.width - width, root.originX - width / 2))
        y: Math.max(0, Math.min(root.height - height, root.originY - height / 2))
        radius: width * 0.42
        color: root.theme.mantle
        border.color: Qt.tint(root.theme.surface1, Qt.alpha(root.accent, mark.check * 0.55))
        opacity: fade
        scale: 0.82 + fade * 0.18 + mark.check * (1 - mark.check) * 0.32
    }

    // One live glyph: retract the rear page and straighten the two lower
    // edges of the front page into the strokes of the check.
    Shape {
        id: mark
        parent: root.opened ? copyAction.iconSlot : receipt
        anchors.centerIn: parent
        width: 18
        height: 18
        scale: root.plugin.s(18) / width
        property real check: 0
        readonly property color ink: root.opened ? copyAction.iconSlot.color : root.accent
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.alpha(mark.ink, 1 - mark.check)
            strokeWidth: 1.6
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 11 - 8 * mark.check
            startY: 2 + 7 * mark.check
            PathLine {
                x: 2
                y: 2 + 7 * mark.check
            }
            PathLine {
                x: 2
                y: 12 - 3 * mark.check
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.alpha(mark.ink, 1 - mark.check)
            strokeWidth: 1.6
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 6 + 10 * mark.check
            startY: 5 - mark.check
            PathLine {
                x: 15 + mark.check
                y: 5 - mark.check
            }
            PathLine {
                x: 15 + mark.check
                y: 16 - 12 * mark.check
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: mark.ink
            strokeWidth: 1.6 + 0.7 * mark.check
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 6 - 4 * mark.check
            startY: 5 + 4 * mark.check
            PathLine {
                x: 6 + mark.check
                y: 16 - 2 * mark.check
            }
            PathLine {
                x: 15 + mark.check
                y: 16 - 12 * mark.check
            }
        }
    }
    SequentialAnimation {
        id: confirmCopy
        NumberAnimation {
            target: mark
            property: "check"
            to: 1
            duration: 170
            easing.type: Easing.OutCubic
        }
        PauseAnimation {
            duration: 310
        }
        NumberAnimation {
            target: mark
            property: "check"
            to: 0
            duration: 155
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: receipt
            property: "fade"
            to: 0
            duration: 125
            easing.type: Easing.InCubic
        }
        onFinished: root.showCopy = false
    }

    component Action: Rectangle {
        id: action
        required property string actionKey
        property string glyph
        readonly property alias iconSlot: icon
        property int count: 0
        readonly property bool removal: actionKey === "remove"
        readonly property color tint: removal ? root.theme.red : root.accent
        width: parent.width
        height: root.plugin.s(34)
        radius: root.plugin.s(9)
        opacity: enabled ? 1 : 0.55
        color: Qt.alpha(tint, hit.pressed ? 0.22 : hit.containsMouse ? 0.13 : 0)
        Behavior on color {
            ColorAnimation {
                duration: 80
            }
        }
        Accessible.role: Accessible.MenuItem
        Accessible.name: label.text
        Accessible.onPressAction: if (enabled)
            root.activate(actionKey)

        PluginIcon {
            id: icon
            anchors.left: parent.left
            anchors.leftMargin: root.plugin.s(9)
            anchors.verticalCenter: parent.verticalCenter
            width: root.plugin.s(18)
            text: action.glyph
            color: action.removal || hit.containsMouse ? action.tint : root.theme.subtext1
            font.pixelSize: root.plugin.s(16)
        }
        PluginText {
            id: label
            anchors.left: icon.right
            anchors.leftMargin: root.plugin.s(10)
            anchors.right: quantity.left
            anchors.rightMargin: root.plugin.s(6)
            anchors.verticalCenter: parent.verticalCenter
            text: root.plugin.t(action.actionKey)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: action.removal ? action.tint : root.theme.text
            font.pixelSize: root.plugin.s(13)
        }
        PluginText {
            id: quantity
            anchors.right: parent.right
            anchors.rightMargin: root.plugin.s(10)
            anchors.verticalCenter: parent.verticalCenter
            text: action.count > 1 ? action.count : ""
            color: root.accent
            font.pixelSize: root.plugin.s(12)
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activate(action.actionKey)
        }
    }
}
