pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

// Loaded synchronously while the departing stack still owns the ListView.
Rectangle {
    id: card
    required property var plugin
    required property var list
    required property color accent
    readonly property var theme: plugin.theme
    radius: plugin.s(16)
    color: theme.base

    Component.onCompleted: {
        const shelf = plugin.main;
        if (!shelf.entries.length) {
            empty.active = true;
            return;
        }
        if (shelf.files.length > 1) {
            const choosing = shelf.selectedFiles.length > 0;
            fan.items = shelf.bundle.slice(-3);
            fan.label = choosing ? plugin.t("selected").replace("%1", shelf.bundle.length).replace("%2", shelf.files.length) : shelf.fileCount(shelf.bundle.length);
            fan.detail = plugin.t(choosing ? "deselect" : "group");
        }
        // Include partial rows at both ends, but never retain the full model.
        const offset = list.contentY - list.originY;
        const first = Math.max(0, Math.floor(offset / list.rowHeight));
        const end = Math.ceil((offset + list.height) / list.rowHeight);
        viewport.y = list.y;
        viewport.height = list.height;
        viewport.offset = first * list.rowHeight - offset;
        rows.model = shelf.entries.slice(first, end);
    }

    TrailRow {
        id: fan
        group: true
        visible: items.length > 0
    }
    Item {
        id: viewport
        property real offset
        width: card.width
        clip: true
        Repeater {
            id: rows
            TrailRow {
                required property int index
                required property var modelData
                y: viewport.offset + index * height
                items: [modelData]
                label: modelData.title || card.plugin.t("image")
                detail: modelData.kind === "file" ? modelData.detail.split("/").pop() || "/" : modelData.detail || card.plugin.t(modelData.kind)
                Component.onCompleted: selected = card.plugin.main.selectedIds.has(modelData.id)
            }
        }
    }
    component TrailRow: Rectangle {
        id: row
        property bool group: false
        property bool selected: false
        property var items: []
        property string label
        property string detail
        width: card.width
        height: card.plugin.s(group ? 82 : 56)
        radius: card.plugin.s(group ? 16 : 12)
        color: group || selected ? card.theme.surface0 : "transparent"
        Preview {
            id: cover
            plugin: card.plugin
            items: row.items
            stack: row.group
            x: card.plugin.s(row.group ? 5 : 10)
            width: card.plugin.s(row.group ? 120 : 38)
            height: card.plugin.s(row.group ? 70 : 38)
            anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            anchors.left: cover.right
            anchors.leftMargin: card.plugin.s(12)
            anchors.right: parent.right
            anchors.rightMargin: card.plugin.s(row.group ? 40 : 70)
            anchors.verticalCenter: parent.verticalCenter
            spacing: card.plugin.s(3)
            PluginText {
                width: parent.width
                text: row.label
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: !row.group && row.items[0]?.kind === "file" ? Text.ElideMiddle : Text.ElideRight
                font.pixelSize: card.plugin.s(row.group ? 17 : 13)
                font.weight: row.group ? Font.DemiBold : Font.Medium
            }
            PluginText {
                width: parent.width
                text: row.detail
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
                font.pixelSize: card.plugin.s(row.group ? 12 : 11)
                color: row.group ? card.accent : card.theme.subtext1
            }
        }
    }

    Loader {
        id: empty
        active: false
        anchors.centerIn: parent
        sourceComponent: Column {
            spacing: card.plugin.s(5)
            PocketMark {
                anchors.horizontalCenter: parent.horizontalCenter
                plugin: card.plugin
                accent: card.accent
                opening: 0
                stretch: 0
            }
            PluginText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.plugin.t("empty")
                font.pixelSize: card.plugin.s(15)
                font.weight: Font.DemiBold
            }
            PluginText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.plugin.t("hint")
                font.pixelSize: card.plugin.s(12)
                color: card.theme.subtext1
            }
        }
    }
}
