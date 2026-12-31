import QtQuick
import QtQuick.Effects
import Quickshell
import qs.sdk

Rectangle {
    id: peek
    required property var plugin
    required property var entry
    required property int availableHeight
    readonly property int inset: plugin.s(14)
    readonly property var theme: plugin.theme
    property color accent: theme.mauve
    readonly property bool file: entry?.kind === "file"
    readonly property string detail: {
        if (!entry) return "";
        if (!file) return entry.kind === "image" ? entry.detail : entry.value;
        const home = Quickshell.env("HOME");
        const path = entry.detail;
        return home && (path === home || path.startsWith(home + "/")) ? "~" + path.slice(home.length) : path;
    }

    implicitHeight: content.height + 2 * inset
    radius: plugin.s(18)
    color: theme.base
    border.color: Qt.tint(theme.surface1, Qt.alpha(accent, 0.4))
    opacity: 0
    Component.onCompleted: opacity = 1
    Behavior on opacity { NumberAnimation { duration: 130 } }

    RectangularShadow {
        z: -1
        anchors.fill: parent
        radius: peek.radius
        blur: peek.plugin.s(18)
        color: Qt.alpha(peek.theme.crust, 0.4)
    }
    Column {
        id: content
        x: peek.inset
        y: peek.inset
        width: parent.width - 2 * peek.inset
        spacing: peek.plugin.s(8)
        ShelfPhoto {
            readonly property real fit: Math.min(1, content.width / Math.max(1, implicitWidth),
                                                peek.availableHeight * 0.6 / Math.max(1, implicitHeight))
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(implicitWidth * fit)
            height: Math.round(implicitHeight * fit)
            radius: peek.plugin.s(10)
            visible: ready
            source: peek.entry?.preview || ""
            sourceSize: Qt.size(content.width * 2, peek.availableHeight * 2)
            fillMode: Image.PreserveAspectFit
        }
        PluginText {
            width: parent.width
            text: !peek.entry ? "" : peek.file ? peek.entry.title : peek.plugin.t(peek.entry.kind)
            color: peek.file ? peek.theme.text : peek.accent
            font.pixelSize: peek.plugin.s(13)
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        PluginText {
            width: parent.width
            text: peek.detail
            font.pixelSize: peek.plugin.s(13)
            textFormat: Text.PlainText
            color: peek.file ? peek.theme.subtext1 : peek.theme.text
            wrapMode: Text.Wrap
            maximumLineCount: peek.file ? 2 : 12
            elide: Text.ElideRight
        }
    }
}
