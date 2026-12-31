pragma ComponentBehavior: Bound
import QtQuick
import "ShelfData.js" as Data

// The native drag outlives its initiating pointer grab and sometimes its delegate.
Item {
    id: transfer
    required property var plugin
    required property var groupThumbnail
    readonly property var shelf: plugin.main
    property bool fromMini: false
    property bool fromPanel: false
    property var picture: null
    // Row and compact thumbnails both expose items and releaseDrag(cancelled).
    property var sourceThumb: null
    property int sourceId: -1
    property int request: 0
    signal finished(bool returning)

    function start(selection, thumbnail, gesture, compact) {
        if (shelf.sending || Drag.active)
            return;
        const ticket = ++request;
        const id = thumbnail.items[0].id;
        // The fan is only the drag image. The original, possibly selected, card owns pickup.
        const cover = !compact && selection.length > 1 && groupThumbnail ? groupThumbnail : thumbnail;
        const begin = image => {
            if (request !== ticket || !gesture?.active || shelf.sending || !thumbnail || thumbnail.items?.[0]?.id !== id)
                return;
            sourceThumb = thumbnail;
            sourceId = id;
            fromMini = compact;
            fromPanel = !compact;
            picture = image;
            Drag.mimeData = Data.mimeData(selection);
            Drag.imageSource = image ? image.url : "";
            Drag.active = true;
        };
        if (!cover.grabToImage(begin))
            begin(null);
    }

    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction
    Drag.proposedAction: Qt.CopyAction
    Drag.hotSpot: Qt.point(plugin.s(16), plugin.s(16))
    Drag.onDragStarted: shelf.sending = true
    Drag.onDragFinished: action => {
        // IgnoreAction can also follow a successful copy. Never remove the original.
        const sameCard = sourceThumb && sourceThumb.items?.[0]?.id === sourceId;
        if (sameCard)
            sourceThumb.releaseDrag(action === Qt.IgnoreAction);
        finished(!!sameCard && fromPanel && action === Qt.IgnoreAction);
        sourceThumb = null;
        Drag.mimeData = {};
        Drag.imageSource = "";
        picture = null;
        fromPanel = false;
        fromMini = false;
        shelf.sending = false;
    }
}
