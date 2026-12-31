pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk

SettingsPage {
    id: page
    readonly property var theme: plugin.theme
    readonly property var gesture: plugin.main?.gesture
    readonly property real controlWidth: Math.min(plugin.s(236), Math.round(width * 0.4))
    spacing: plugin.s(6)

    component OptionRow: SettingsRow {
        required property string settingKey
        title: page.plugin.t(settingKey)
        searchable: false
        wrapText: true
        stackBelowWidth: 0
        verticalPadding: page.plugin.s(9)
        descriptionColor: page.theme.subtext1
        baseColor: Qt.alpha(page.theme.surface1, 0.35)
        borderColor: page.theme.mauve
    }

    component ChoiceRow: OptionRow {
        id: choiceRow
        required property var choices
        borderWidth: selector.activeFocus ? 1 : 0

        PluginDropdown {
            id: selector
            Layout.fillWidth: choiceRow.stacked
            Layout.preferredWidth: page.controlWidth
            plugin: page.plugin
            settingKey: choiceRow.settingKey
            values: choiceRow.choices
            options: values.map(key => page.plugin.t(key))
            defaultValue: values[0]
            fuzzySearch: false
            Accessible.name: choiceRow.title
            Accessible.role: Accessible.ComboBox
            Accessible.description: currentValue
            Accessible.onPressAction: openPopup()
        }
    }

    component ToggleRow: OptionRow {
        id: toggleRow
        borderWidth: toggle.activeFocus ? 1 : 0

        PluginSwitch {
            id: toggle
            plugin: page.plugin
            settingKey: toggleRow.settingKey
            defaultValue: true
            Accessible.name: toggleRow.title
            Accessible.role: Accessible.CheckBox
            Accessible.checked: checked
            Accessible.onToggleAction: toggled(!checked)
        }
    }

    component SliderRow: OptionRow {
        id: sliderRow
        property bool adjustable: true
        readonly property alias effectiveValue: slider.effectiveValue
        stackBelowWidth: 410
        controlSpacing: page.plugin.s(10)
        borderWidth: slider.activeFocus ? 1 : 0
        titleColor: adjustable ? page.theme.text : page.theme.subtext0

        PluginSlider {
            id: slider
            Layout.fillWidth: sliderRow.stacked
            Layout.preferredWidth: page.controlWidth - amount.Layout.preferredWidth - sliderRow.controlSpacing
            plugin: page.plugin
            settingKey: sliderRow.settingKey
            enabled: sliderRow.adjustable
            from: 0
            to: 100
            stepSize: 5
            defaultValue: 50
            alwaysShowHandle: true
            showValueBubble: false
            Accessible.name: sliderRow.title
            Accessible.role: Accessible.Slider
            Accessible.description: amount.text
            Accessible.onIncreaseAction: nudge(1)
            Accessible.onDecreaseAction: nudge(-1)
        }
        PluginText {
            id: amount
            Layout.preferredWidth: page.plugin.s(42)
            horizontalAlignment: Text.AlignRight
            text: Math.round(slider.effectiveValue) + Qt.locale().percent
            font.weight: Font.DemiBold
            color: !slider.enabled ? page.theme.subtext0 : slider.isDragging || slider.activeFocus ? page.theme.mauve : page.theme.text
        }
    }

    ShelfPreview {
        Layout.fillWidth: true
        Layout.bottomMargin: page.spacing
        plugin: page.plugin
        position: positionSlider.effectiveValue
    }
    ChoiceRow {
        settingKey: "edge"
        choices: ["right", "left"]
    }
    SliderRow {
        id: positionSlider
        settingKey: "position"
    }
    ChoiceRow {
        settingKey: "emptyTab"
        choices: ["auto", "always"]
        stackBelowWidth: 370
        description: page.plugin.main?.alwaysVisible ? "" : page.plugin.t(page.gesture?.tracksDrags ? "autoHint" : "fallbackHint")
    }
    ToggleRow {
        settingKey: "dragPeek"
        description: page.plugin.t("dragPeekHint")
    }
    ToggleRow {
        settingKey: "shake"
        description: page.plugin.t("shakeHelp")
    }
    SliderRow {
        settingKey: "sensitivity"
        adjustable: !!page.gesture?.shakeEnabled
        description: page.plugin.t("sensitivityHint")
    }

    RowLayout {
        id: statusRow
        readonly property string status: page.gesture?.status ?? ""
        visible: status !== ""
        Layout.fillWidth: true
        Layout.leftMargin: page.plugin.s(14)
        Layout.rightMargin: page.plugin.s(14)
        Layout.topMargin: page.plugin.s(4)
        spacing: page.plugin.s(8)

        Rectangle {
            implicitWidth: page.plugin.s(7)
            implicitHeight: implicitWidth
            radius: width / 2
            color: page.gesture?.ready ? page.theme.green
                 : statusRow.status === "gesturesOff" ? page.theme.subtext0
                 : statusRow.status === "gesturesStarting" ? page.theme.mauve : page.theme.peach
        }
        PluginText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            color: page.theme.subtext1
            font.pixelSize: page.plugin.s(12)
            wrapMode: Text.Wrap
            text: statusRow.status === "gesturesDenied"
                ? page.plugin.t("gesturesDenied").arg(page.gesture.missingPermissions.join(", "))
                : page.plugin.t(statusRow.status)
        }
        PluginButton {
            visible: !!page.gesture?.requested && !!page.gesture.failure && statusRow.status === page.gesture.failure
            text: page.plugin.t("retry")
            Accessible.name: text
            Accessible.role: Accessible.Button
            Accessible.onPressAction: clicked()
            onClicked: page.gesture.start()
        }
    }
}
