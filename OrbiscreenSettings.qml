import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "orbiscreen"

    component SectionCard: StyledRect {
        id: card
        width: parent.width
        height: cardColumn.implicitHeight + Theme.spacingL * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainer

        required property string title
        property string icon: ""
        default property alias content: cardColumn.data

        function loadValue() {
            for (let i = 0; i < cardColumn.children.length; i++) {
                const child = cardColumn.children[i]
                if (child.loadValue)
                    child.loadValue()
            }
        }

        Column {
            id: cardColumn
            width: parent.width - Theme.spacingL * 2
            anchors.centerIn: parent
            spacing: Theme.spacingM

            Row {
                width: parent.width
                spacing: Theme.spacingS

                DIcon {
                    name: card.icon
                    size: 18
                    color: Theme.surfaceText
                    visible: card.icon !== ""
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: card.title
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.Bold
                    color: Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    SectionCard {
        title: I18n.tr("Display")
        icon: "monitor"

        SelectionSetting {
            settingKey: "resolutionPreset"
            label: I18n.tr("Resolution preset")
            description: I18n.tr("Virtual display resolution advertised through EVDI EDID.")
            options: [
                { value: "1680x1188", label: I18n.tr("1680×1188 (Pad 7:5 Crisp)") },
                { value: "1980x2800", label: I18n.tr("1980×2800 (Pad Native Portrait)") },
                { value: "2800x1980", label: I18n.tr("2800×1980 (Pad Native Landscape)") },
                { value: "1400x990", label: I18n.tr("1400×990 (Pad 7:5 Compact)") },
                { value: "1920x1080", label: I18n.tr("1920×1080 (Full HD 16:9)") },
                { value: "1920x1200", label: I18n.tr("1920×1200 (WUXGA 16:10)") },
                { value: "2560x1440", label: I18n.tr("2560×1440 (QHD 16:9)") },
                { value: "2560x1600", label: I18n.tr("2560×1600 (WQXGA 16:10)") },
                { value: "1280x800", label: I18n.tr("1280×800 (WXGA 16:10)") },
                { value: "custom", label: I18n.tr("Custom dimensions") }
            ]
            defaultValue: "1680x1188"
        }

        StringSetting {
            settingKey: "customWidth"
            label: I18n.tr("Custom width (px)")
            description: I18n.tr("Used when Resolution preset is set to Custom dimensions (320–7680).")
            placeholder: "1680"
            defaultValue: "1680"
        }

        StringSetting {
            settingKey: "customHeight"
            label: I18n.tr("Custom height (px)")
            description: I18n.tr("Used when Resolution preset is set to Custom dimensions (240–4320).")
            placeholder: "1188"
            defaultValue: "1188"
        }

        SelectionSetting {
            settingKey: "refreshRate"
            label: I18n.tr("Refresh rate")
            description: I18n.tr("Target refresh rate of the virtual display.")
            options: [
                { value: "30", label: I18n.tr("30 Hz") },
                { value: "60", label: I18n.tr("60 Hz") },
                { value: "90", label: I18n.tr("90 Hz") },
                { value: "120", label: I18n.tr("120 Hz") }
            ]
            defaultValue: "90"
        }

        SelectionSetting {
            settingKey: "fallbackRefreshRate"
            label: I18n.tr("Fallback refresh rate")
            description: I18n.tr("Refresh rate target if the daemon steps down from the target rate.")
            options: [
                { value: "30", label: I18n.tr("30 Hz") },
                { value: "60", label: I18n.tr("60 Hz") },
                { value: "90", label: I18n.tr("90 Hz") }
            ]
            defaultValue: "60"
        }

        SelectionSetting {
            settingKey: "scale"
            label: I18n.tr("Display scale")
            description: I18n.tr("Fractional or integer scale applied to the virtual output in niri.")
            options: [
                { value: "1.0", label: I18n.tr("1.0× (100%)") },
                { value: "1.2", label: I18n.tr("1.2× (120%)") },
                { value: "1.25", label: I18n.tr("1.25× (125%)") },
                { value: "1.5", label: I18n.tr("1.5× (150%)") },
                { value: "1.75", label: I18n.tr("1.75× (175%)") },
                { value: "2.0", label: I18n.tr("2.0× (200%)") }
            ]
            defaultValue: "1.2"
        }

        SelectionSetting {
            settingKey: "transform"
            label: I18n.tr("Rotation")
            description: I18n.tr("Counter-clockwise niri output transform for portrait or rotated tablets.")
            options: [
                { value: "normal", label: I18n.tr("0° (Normal)") },
                { value: "90", label: I18n.tr("90° counter-clockwise") },
                { value: "180", label: I18n.tr("180° (Inverted)") },
                { value: "270", label: I18n.tr("270° counter-clockwise") }
            ]
            defaultValue: "normal"
        }
    }

    SectionCard {
        title: I18n.tr("Position & Attachment")
        icon: "dashboard"

        SelectionSetting {
            settingKey: "attachSide"
            label: I18n.tr("Attach side")
            description: I18n.tr("Which edge of your primary display the virtual screen attaches to.")
            options: [
                { value: "left", label: I18n.tr("Left of primary") },
                { value: "right", label: I18n.tr("Right of primary") },
                { value: "top", label: I18n.tr("Above primary") },
                { value: "bottom", label: I18n.tr("Below primary") }
            ]
            defaultValue: "left"
        }

        SelectionSetting {
            settingKey: "attachAlign"
            label: I18n.tr("Edge alignment")
            description: I18n.tr("Alignment along the shared edge (Top/Center/Bottom for left/right, Left/Center/Right for top/bottom).")
            options: [
                { value: "center", label: I18n.tr("Center") },
                { value: "start", label: I18n.tr("Start (Top / Left)") },
                { value: "end", label: I18n.tr("End (Bottom / Right)") }
            ]
            defaultValue: "center"
        }

        StringSetting {
            settingKey: "primaryOutput"
            label: I18n.tr("Primary output name (optional)")
            description: I18n.tr("Leave blank to auto-detect your laptop/main display (e.g. eDP-1).")
            placeholder: "Auto (eDP-1)"
            defaultValue: ""
        }
    }

    SectionCard {
        title: I18n.tr("Encoding & Stream")
        icon: "tune"

        Column {
            id: bitrateSetting
            width: parent.width
            spacing: Theme.spacingXS

            property int value: 50

            function loadValue() {
                value = Number(root.loadValue("bitrateMbps", 50)) || 50
                if (!bitrateSlider.isDragging)
                    bitrateSlider.value = value
            }

            Component.onCompleted: Qt.callLater(loadValue)

            Row {
                width: parent.width
                StyledText {
                    width: parent.width - bitrateValueText.width
                    text: I18n.tr("Video bitrate")
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }
                StyledText {
                    id: bitrateValueText
                    text: (bitrateSlider ? bitrateSlider.value : bitrateSetting.value) + " Mbps"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            StyledText {
                width: parent.width
                text: I18n.tr("Target stream bitrate written to orbiscreen.toml (5–100 Mbps). 40–60 Mbps works well on 5 GHz Wi-Fi.")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                wrapMode: Text.WordWrap
            }

            DSlider {
                id: bitrateSlider
                width: parent.width
                minimum: 5
                maximum: 100
                step: 5
                value: bitrateSetting.value
                unit: " Mbps"
                wheelEnabled: false
                upDownKeysStep: false
                onSliderDragFinished: finalValue => {
                    bitrateSetting.value = finalValue
                    root.saveValue("bitrateMbps", finalValue)
                }
            }
        }

        SelectionSetting {
            settingKey: "encoder"
            label: I18n.tr("Encoder / Codec")
            description: I18n.tr("GStreamer encoder preference. Software x264 is fastest when no hardware VAAPI/NVENC is available.")
            options: [
                { value: "x264", label: I18n.tr("x264 — H.264 Software") },
                { value: "auto", label: I18n.tr("Auto — H.264 (HW preferred)") },
                { value: "vaapi", label: I18n.tr("VAAPI — H.264 Hardware") },
                { value: "nvenc", label: I18n.tr("NVENC — H.264 Hardware") },
                { value: "hevc-auto", label: I18n.tr("HEVC Auto — H.265 (HW preferred)") },
                { value: "hevc-vaapi", label: I18n.tr("HEVC VAAPI — H.265 Hardware") },
                { value: "hevc-nvenc", label: I18n.tr("HEVC NVENC — H.265 Hardware") },
                { value: "hevc-x265", label: I18n.tr("HEVC x265 — H.265 Software") }
            ]
            defaultValue: "x264"
        }

        SelectionSetting {
            settingKey: "captureBackend"
            label: I18n.tr("Capture backend")
            description: I18n.tr("Leave on Auto to follow the compositor's recommended capture chain (EVDI → screencopy → portal).")
            options: [
                { value: "auto", label: I18n.tr("Auto (Recommended)") },
                { value: "evdi", label: I18n.tr("EVDI") },
                { value: "screencopy", label: I18n.tr("wlr-screencopy") },
                { value: "portal", label: I18n.tr("Desktop Portal") },
                { value: "mirror", label: I18n.tr("Mirror") }
            ]
            defaultValue: "auto"
        }
    }

    SectionCard {
        title: I18n.tr("Service & Network")
        icon: "settings"

        ToggleSetting {
            settingKey: "autoStart"
            label: I18n.tr("Start virtual display with DMS")
            description: I18n.tr("Automatically start orbiscreen.service and position the virtual screen when the shell loads.")
            defaultValue: false
        }

        StringSetting {
            settingKey: "signalingPort"
            label: I18n.tr("Signaling port")
            description: I18n.tr("HTTP signaling port (UDP uses port+1, HTTPS/WebTransport uses port+2).")
            placeholder: "8788"
            defaultValue: "8788"
        }

        ToggleSetting {
            settingKey: "mdnsAdvertise"
            label: I18n.tr("Advertise over mDNS")
            description: I18n.tr("Broadcast this host on the local network for automatic discovery.")
            defaultValue: true
        }

        ToggleSetting {
            settingKey: "showStatusText"
            label: I18n.tr("Show status label in bar")
            description: I18n.tr("Display On/Off or refresh rate next to the dual-display icon in the horizontal bar.")
            defaultValue: false
        }
    }
}
