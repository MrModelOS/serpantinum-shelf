pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Item {
    id: root
    required property var plugin
    required property var items
    visible: false

    // Match the newest-first cover order. Never hand a link or a data URI to the decoder.
    readonly property string picture: {
        for (let i = (items?.length || 0) - 1; i >= 0; --i) {
            const item = items[i];
            if (item?.kind === "file" && /^file:\/\/(?:localhost)?\//i.test(item.preview))
                return item.preview;
        }
        return "";
    }
    // Keep the last swatch while the next file is settling or being decoded.
    // Destroying a quantizer must not send the whole shelf back through mauve.
    property color swatch: "transparent"
    readonly property color accent: flow
    function sample(colors) {
        let best = "transparent", chroma = 0.1;
        for (let i = 0; i < (colors?.length || 0); ++i) {
            const c = colors[i];
            const range = c.a * (Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b));
            if (range > chroma) {
                chroma = range;
                best = c;
            }
        }
        swatch = best;
    }
    property color flow: {
        if (!swatch.a)
            return plugin.theme.mauve;

        // The group caption sits on a tint of the accent, not directly on the base.
        for (let i = 0; i <= 10; ++i) {
            const ink = Qt.tint(Qt.alpha(swatch, 1), Qt.alpha(plugin.theme.text, i / 10));
            const fg = luminance(ink), bg = luminance(Qt.tint(plugin.theme.base, Qt.alpha(ink, 0.16)));
            if (Math.max(fg, bg) + 0.05 >= 4.5 * (Math.min(fg, bg) + 0.05))
                return ink;
        }
        return plugin.theme.mauve;
    }

    Behavior on flow {
        ColorAnimation {
            duration: 290
            easing.type: Easing.InOutSine
        }
    }

    function linear(channel) {
        return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
    }

    function luminance(color) {
        return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
    }

    // Retire the previous decoder immediately; sample only once scrolling settles.
    onPictureChanged: settle.restart()
    Timer {
        id: settle
        interval: 100
        onTriggered: {
            sampler.file = root.picture;
            if (!sampler.file)
                root.swatch = "transparent";
        }
    }
    Loader {
        id: sampler
        property string file: ""
        active: file !== "" && file === root.picture
        sourceComponent: ColorQuantizer {
            source: sampler.file
            rescaleSize: 64
            depth: 2
            onColorsChanged: {
                if (colors.length && sampler.file === root.picture)
                    root.sample(colors);
            }
        }
    }
}
