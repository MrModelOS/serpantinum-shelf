pragma ComponentBehavior: Bound
import QtQuick
import qs.sdk

Item {
    id: root
    required property var plugin
    required property var items
    property bool spread: false
    property bool stack: (items?.length || 0) > 1
    readonly property int layers: Math.min(3, items?.length || 0)
    readonly property var theme: plugin.theme
    property real opening: stack && spread ? 1 : 0
    Behavior on opening { SpringAnimation { spring: 4; damping: 0.34; epsilon: 0.004 } }

    Repeater {
        model: root.layers
        delegate: Item {
            id: page
            required property int index
            // Index zero always holds the newest item, even as the fan grows.
            readonly property int depth: index
            readonly property var entry: root.items && root.items[root.items.length - 1 - depth]
            readonly property string kind: entry?.kind || ""
            readonly property string extension: entry?.ext || ""
            readonly property bool archive: /^(ZIP|7Z|TAR|GZ|XZ|RAR|ZST|BZ2)$/.test(extension)
            readonly property bool image: kind === "image" || !!entry?.preview
            readonly property color ink: {
                if (kind === "link") return root.theme.sapphire;
                if (kind === "text") return root.theme.peach;
                if (image) return root.theme.green;
                if (extension === "PDF") return root.theme.red;
                if (archive) return root.theme.yellow;
                return root.theme.blue;
            }
            readonly property real offset: root.layers === 3 ? (depth === 0 ? 0 : depth === 1 ? 1 : -1)
                                         : root.layers === 2 ? (depth === 0 ? 0.65 : -0.65) : 0
            visible: !!kind
            z: -depth
            width: Math.round(root.height * (root.stack ? 0.72 : 1))
            height: width
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: width * offset * (0.36 + 0.19 * root.opening)
            anchors.verticalCenterOffset: width * (depth ? 0.045 : -0.07 * root.opening)
            rotation: offset * (11 + 8 * root.opening)
            // The software renderer crops a supersampled layer at fractional DPR.
            layer.enabled: root.stack && GraphicsInfo.api !== GraphicsInfo.Software
            layer.smooth: true
            layer.textureSize: Qt.size(120, 120)

            Rectangle {
                id: cover
                anchors.fill: parent
                readonly property bool document: page.kind === "file" && !!page.extension && !page.image && width >= root.plugin.s(32)
                radius: width * 0.2
                color: Qt.tint(root.theme.mantle, Qt.alpha(page.ink, 0.14))
                border.width: root.stack ? root.plugin.s(2) : 1
                border.color: root.stack ? root.theme.base : Qt.alpha(root.theme.text, 0.09)
                PluginIcon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: cover.document ? -page.width * 0.15 : 0
                    visible: !picture.ready
                    text: page.kind === "link" ? "󰌷" : page.kind === "text" ? "󰦨" : page.image ? "󰋩" : page.archive ? "" : "󰈔"
                    color: page.ink
                    font.pixelSize: Math.max(1, Math.round(page.width * (cover.document ? 0.39 : 0.56)))
                }
                PluginText {
                    visible: cover.document
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: page.width * 0.2
                    width: parent.width * 0.86
                    horizontalAlignment: Text.AlignHCenter
                    text: page.extension
                    textFormat: Text.PlainText
                    color: Qt.tint(page.ink, Qt.alpha(root.theme.text, 0.32))
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(1, Math.round(page.width * 0.275))
                    minimumPixelSize: Math.max(1, Math.round(page.width * 0.15))
                    fontSizeMode: Text.HorizontalFit
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
                ShelfPhoto {
                    id: picture
                    anchors.fill: parent
                    anchors.margins: cover.border.width
                    radius: Math.max(0, cover.radius - cover.border.width)
                    source: page.entry?.preview || ""
                    sourceSize: Qt.size(160, 160)
                    fillMode: Image.PreserveAspectCrop
                }
            }
        }
    }
}
