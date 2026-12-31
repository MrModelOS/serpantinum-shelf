pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.sdk

Rectangle {
    id: root
    required property var plugin
    required property real position
    readonly property var theme: plugin.theme
    readonly property var main: plugin.main
    readonly property var gesture: main?.gesture
    readonly property bool atLeft: !!main?.onLeftEdge
    readonly property bool showEmpty: !!main?.alwaysVisible || !gesture?.tracksDrags
    readonly property bool canShake: !!gesture?.shakeEnabled && !!gesture?.ready

    implicitHeight: desk.height + caption.implicitHeight + plugin.s(26)
    radius: theme.borderRadius
    color: theme.mantle
    clip: true

    enum Phase { Idle, Pressing, Dragging, Flying, Returning, Done }
    property int phase: ShelfPreview.Idle
    readonly property bool dragging: phase === ShelfPreview.Dragging
    readonly property bool flying: phase === ShelfPreview.Flying
    readonly property bool done: phase === ShelfPreview.Done
    property bool summoned: false
    property real progress: 0
    property point offset
    property bool initialized: false
    Component.onCompleted: initialized = true
    onPositionChanged: adjust()
    onAtLeftChanged: {
        adjust();
        if (initialized && visible) enter.restart();
    }
    onVisibleChanged: if (!visible && initialized) reset()
    onCanShakeChanged: if (!canShake) summoned = false

    function adjust() {
        if (!initialized || !visible) return;
        reset();
        adjusting.restart();
    }
    function reset() {
        travel.stop();
        receipt.stop();
        adjusting.stop();
        phase = ShelfPreview.Idle;
        summoned = false;
        progress = 0;
        offset = Qt.point(0, 0);
    }
    function fly(accepted) {
        travel.duration = !accepted ? 240 : dragging ? 320 : 650;
        phase = accepted ? ShelfPreview.Flying : ShelfPreview.Returning;
        travel.start();
    }
    function demonstrate() {
        if (phase === ShelfPreview.Idle) fly(true);
    }
    Timer { id: adjusting; interval: 1300 }
    Timer { id: receipt; interval: 1250; onTriggered: root.reset() }
    NumberAnimation {
        id: travel
        target: root
        property: "progress"
        to: 1
        easing.type: Easing.InOutCubic
        onFinished: {
            if (root.flying) {
                root.phase = ShelfPreview.Done;
                receipt.start();
            } else {
                root.reset();
            }
        }
    }
    Connections {
        target: root.main
        enabled: root.dragging && root.canShake
        function onShaken() { root.summoned = true; }
    }

    Item {
        id: desk
        x: root.plugin.s(6)
        y: x
        width: Math.max(0, root.width - 2 * x)
        height: root.plugin.s(128)
        clip: true
        readonly property real unit: Math.min(height / 128, width / 168)
        readonly property real reach: 57 * unit
        readonly property real dockX: root.atLeft ? 4 * unit + reach / 2 : width - 4 * unit - reach / 2
        readonly property real dockY: height / 2 + (height - 72 * unit) * (root.position / 100 - 0.5)
        // Measure against the fully open, stationary target, not its animated rim.
        readonly property real distance: Math.hypot((file.cx - dockX) / 34, (file.cy - dockY) / 38)
        readonly property bool hot: root.dragging && (root.summoned || distance <= unit
            || (Math.abs(button.x + pointer.mouseX - dockX) <= reach / 2
                && Math.abs(button.y + pointer.mouseY - dockY) <= 30 * unit))
        readonly property real attraction: hot || root.summoned || root.done ? 1
            : root.dragging || root.flying ? Math.max(0, Math.min(1, 2 - distance / Math.max(unit, 0.01))) : 0

        // The entire wallpaper is one static texture, independent of pointer motion.
        Canvas {
            anchors.fill: parent
            readonly property var paints: ({
                night: Qt.tint(root.theme.mantle, Qt.alpha(root.theme.mauve, 0.37)),
                dusk: Qt.tint(root.theme.mauve, Qt.alpha(root.theme.peach, 0.47)),
                horizon: root.theme.peach,
                light: Qt.tint(root.theme.peach, Qt.alpha("white", 0.74)),
                far: Qt.tint(root.theme.base, Qt.alpha(root.theme.mauve, 0.69)),
                near: Qt.tint(root.theme.base, Qt.alpha(root.theme.blue, 0.35)),
                shade: Qt.tint(root.theme.crust, Qt.alpha(root.theme.mauve, 0.22)),
                forest: root.theme.crust
            })
            readonly property real corner: Math.max(0, root.radius - desk.x)
            onPaintsChanged: requestPaint()
            onCornerChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), w = width, h = height, u = desk.unit;
                c.reset();
                c.beginPath();
                c.roundedRect(0, 0, w, h, corner, corner);
                c.clip();
                const sky = c.createLinearGradient(0, 0, 0, h * 0.74);
                sky.addColorStop(0, paints.night);
                sky.addColorStop(0.65, paints.dusk);
                sky.addColorStop(1, paints.horizon);
                c.fillStyle = sky;
                c.fillRect(0, 0, w, h);

                function disk(radius, alpha) {
                    c.fillStyle = Qt.alpha(paints.light, alpha);
                    c.beginPath();
                    c.arc(w * 0.26, h * 0.45, radius * u, 0, 2 * Math.PI);
                    c.fill();
                }
                disk(32, 0.09);
                disk(23, 0.17);
                disk(15, 1);
                c.fillStyle = paints.light;
                for (const [px, py, r] of [[8, 24, 2], [17, 15, 1], [34, 28, 1], [40, 11, 2],
                        [58, 18, 1], [66, 31, 2], [73, 12, 1], [85, 23, 2], [94, 10, 1]]) {
                    const x = w * px / 100, y = h * py / 100, s = r * u;
                    c.fillRect(x - s, y - u / 2, 2 * s, u);
                    c.fillRect(x - u / 2, y - s, u, 2 * s);
                }
                function ridge(color, points) {
                    c.fillStyle = color;
                    c.beginPath();
                    c.moveTo(0, h);
                    for (let i = 0; i < points.length; i += 2)
                        c.lineTo(w * points[i] / 100, h * points[i + 1] / 100);
                    c.lineTo(w, h);
                    c.closePath();
                    c.fill();
                }
                ridge(paints.far, [0, 52, 8, 46, 13, 54, 18, 47, 31, 65, 39, 49, 52, 70, 63, 54, 68, 57, 78, 35, 91, 56, 100, 43]);
                ridge(paints.near, [0, 43, 13, 63, 21, 60, 33, 75, 43, 69, 49, 77, 62, 65, 69, 68, 78, 35, 77, 49, 88, 65, 100, 54]);
                ridge(paints.shade, [0, 62, 12, 68, 25, 82, 37, 76, 49, 84, 64, 69, 71, 74, 84, 59, 91, 64, 100, 52]);
                ridge(paints.forest, [0, 73, 16, 86, 33, 91, 49, 88, 65, 94, 83, 80, 100, 69]);
                for (const [px, py, size] of [[4, 78, 16], [7, 81, 24], [11, 84, 12], [15, 87, 16],
                        [78, 86, 12], [84, 82, 19], [88, 79, 14], [93, 76, 26], [97, 74, 17]]) {
                    const x = w * px / 100, y = h * py / 100, s = size * u;
                    c.beginPath();
                    c.moveTo(x, y - s);
                    c.lineTo(x + s * 0.29, y);
                    c.lineTo(x - s * 0.29, y);
                    c.closePath();
                    c.fill();
                }
            }
        }

        Rectangle {
            id: tab
            property real reveal: root.showEmpty || adjusting.running || root.dragging || root.flying || root.done ? 1 : 0
            property real expansion: desk.attraction
            readonly property bool floating: root.summoned && root.dragging
            property real entering: 0
            readonly property real inset: Math.max(1 - reveal, entering) * (width + desk.unit * 5)
            NumberAnimation on entering {
                id: enter
                running: false
                from: 1
                to: 0
                duration: 230
                easing.type: Easing.OutCubic
            }
            width: desk.unit * (35 + 22 * expansion)
            height: desk.unit * (49 + 11 * expansion)
            x: floating ? Math.max(0, Math.min(desk.width - width, file.cx - width / 2))
                        : root.atLeft ? desk.unit * 4 - inset : desk.width - width - desk.unit * 4 + inset
            y: floating ? Math.max(0, Math.min(desk.height - height, file.cy - height / 2 + desk.unit * 12))
                        : desk.dockY - height / 2
            radius: desk.unit * 13
            color: root.done ? root.theme.green
                 : desk.hot || root.flying ? Qt.tint(root.theme.base, Qt.alpha(root.theme.mauve, 0.34))
                 : root.theme.base
            opacity: reveal
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on reveal { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on expansion { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on x {
                enabled: root.summoned
                NumberAnimation { duration: 135; easing.type: Easing.OutCubic }
            }
            Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            PocketMark {
                anchors.centerIn: parent
                plugin: root.plugin
                accent: root.theme.mauve
                opening: tab.expansion
                stretch: tab.expansion
                snap: desk.hot ? 1 : 0
                scale: tab.width * 0.7 / width
                visible: !root.done
            }
            PluginIcon {
                anchors.centerIn: parent
                text: "󰄬"
                color: root.theme.crust
                font.pixelSize: Math.max(1, Math.round(32 * desk.unit))
                scale: root.done ? 1 : 0
                Behavior on scale { NumberAnimation { duration: 230; easing.type: Easing.OutBack } }
            }
        }

        // Only this stationary button takes presses. Moving the illustration never
        // changes the grab coordinates or steals a scroll elsewhere on the page.
        Rectangle {
            id: button
            anchors.centerIn: parent
            width: 58 * desk.unit
            height: 66 * desk.unit
            radius: 16 * desk.unit
            color: activeFocus ? Qt.tint(root.theme.base, Qt.alpha(root.theme.mauve, pointer.containsMouse ? 0.4 : 0.3))
                 : pointer.containsMouse ? root.theme.surface1 : root.theme.surface0
            Behavior on color { ColorAnimation { duration: 120 } }
            opacity: root.phase === ShelfPreview.Idle || root.phase === ShelfPreview.Pressing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 130 } }
            activeFocusOnTab: true
            Accessible.name: root.plugin.t("previewPlay")
            Accessible.description: caption.text
            Accessible.role: Accessible.Button
            Accessible.onPressAction: root.demonstrate()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    event.accepted = true;
                    if (!event.isAutoRepeat) root.demonstrate();
                } else if (event.key === Qt.Key_Escape && root.phase !== ShelfPreview.Idle) {
                    event.accepted = true;
                    root.reset();
                }
            }
            MouseArea {
                id: pointer
                anchors.fill: parent
                enabled: root.phase === ShelfPreview.Idle || root.phase === ShelfPreview.Pressing || root.dragging
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point origin
                onPressed: mouse => {
                    button.forceActiveFocus(Qt.MouseFocusReason);
                    origin = Qt.point(mouse.x, mouse.y);
                    root.phase = ShelfPreview.Pressing;
                }
                function move(mouse) {
                    const dx = mouse.x - origin.x, dy = mouse.y - origin.y;
                    if (!root.dragging && (root.phase !== ShelfPreview.Pressing || Math.hypot(dx, dy) < root.plugin.s(4))) return;
                    root.offset = Qt.point(dx, dy);
                    root.phase = ShelfPreview.Dragging;
                }
                onPositionChanged: mouse => { if (pressed) move(mouse); }
                onReleased: mouse => {
                    move(mouse);
                    if (root.phase === ShelfPreview.Pressing) {
                        root.fly(true);
                    } else if (root.dragging) {
                        const p = pointer.mapToItem(desk, mouse.x, mouse.y);
                        root.fly(desk.contains(p) && desk.hot);
                    }
                }
                onCanceled: root.reset()
            }
        }

        Shape {
            id: file
            readonly property real t: root.progress
            readonly property real startX: Math.max(18 * desk.unit, Math.min(desk.width - 18 * desk.unit, desk.width / 2 + root.offset.x))
            readonly property real startY: Math.max(22 * desk.unit, Math.min(desk.height - 22 * desk.unit, desk.height / 2 + root.offset.y))
            readonly property real cx: startX + t * ((root.flying ? desk.dockX : desk.width / 2) - startX)
            readonly property real cy: startY + t * ((root.flying ? desk.dockY : desk.height / 2) - startY)
                - (root.flying ? 56 * desk.unit * t * (1 - t) : 0)
            property real lift: root.dragging || root.flying || pointer.containsMouse || button.activeFocus ? 1 : 0
            Behavior on lift { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            x: cx - width / 2
            y: cy - height / 2
            width: 36
            height: 46
            property real sizeFactor: root.done ? 0 : root.phase === ShelfPreview.Pressing ? 0.88 : 1
            Behavior on sizeFactor {
                enabled: !root.done
                NumberAnimation { duration: 180; easing.type: Easing.OutBack }
            }
            scale: desk.unit * (1 + lift * 0.09) * sizeFactor * (root.flying ? 1 - t * t : 1)
            rotation: (root.atLeft ? -1 : 1) * (lift * 6 + (root.flying ? 15 * t : 0))
            opacity: desk.hot ? 0.55 : 1
            Behavior on opacity { NumberAnimation { duration: 100 } }
            ShapePath {
                strokeColor: "transparent"
                fillColor: root.theme.text
                PathSvg { path: "M6 0 H23 L36 13 V40 Q36 46 30 46 H6 Q0 46 0 40 V6 Q0 0 6 0 Z" }
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: root.theme.mauve
                PathSvg { path: "M23 0 V8 Q23 13 28 13 H36 Z" }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.theme.base
                strokeWidth: 2.8
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M8 20 H28 M8 27 H28 M8 34 H20" }
            }
        }
    }

    PluginText {
        id: caption
        anchors.top: desk.bottom
        anchors.topMargin: root.plugin.s(9)
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(1, parent.width - root.plugin.s(24))
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: root.done ? root.theme.green : root.theme.subtext1
        text: root.plugin.t(root.done ? "previewDone" : !root.dragging ? "previewHint"
                          : root.canShake && !desk.hot ? "previewShake" : "previewDrag")
    }
}
