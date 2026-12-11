import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "linuxSmilies"

    StyledText {
        width: parent.width
        text: "Linux Smilies"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Toggle anytime with `dms ipc call smilies toggle` (e.g. bound to Super + . in Hyprland)."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    ToggleSetting {
        settingKey: "restoreClipboard"
        label: "Preserve Previous Clipboard"
        description: "Restore your existing clipboard after inserting an emoji so DMS clipboard history stays clean"
        defaultValue: true
    }

    SliderSetting {
        settingKey: "columns"
        label: "Grid Columns"
        description: "Number of smiley columns per row (7–12)"
        defaultValue: 9
        minimum: 7
        maximum: 12
        unit: ""
        startIcon: "grid_view"
    }

    SliderSetting {
        settingKey: "maxRecent"
        label: "Recently Used Count"
        description: "Maximum number of smilies shown in the Recently Used strip"
        defaultValue: 18
        minimum: 9
        maximum: 36
        unit: ""
        startIcon: "history"
    }

    Row {
        width: parent.width
        spacing: Theme.spacingM

        DButton {
            text: "Clear Recently Used History"
            variant: "tonal"
            onClicked: {
                const current = parseInt(root.loadValue("clearHistoryNonce", 0)) || 0;
                root.saveValue("clearHistoryNonce", current + 1);
            }
        }
    }
}
