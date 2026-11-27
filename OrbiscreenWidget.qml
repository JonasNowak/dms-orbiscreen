import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root
    pluginId: "orbiscreen"

    property string pluginDir: {
        var url = Qt.resolvedUrl(".")
        var path = url.toString()
        if (path.indexOf("file://") === 0) path = path.substring(7)
        return path
    }

    // --- Settings (persisted through pluginData) ---
    property string resolutionPreset: "1680x1188"
    property string customWidth: "1680"
    property string customHeight: "1188"
    property string refreshRate: "90"
    property string fallbackRefreshRate: "60"
    property int bitrateMbps: 50
    property string encoder: "x264"
    property string captureBackend: "auto"
    property string attachSide: "left"
    property string attachAlign: "center"
    property string displayScale: "1.2"
    property string displayTransform: "normal"
    property bool showStatusText: false

    // --- Live status (written by the daemon) ---
    property var status: null
    readonly property bool daemonRunning: status !== null && status.running === true
    readonly property int activeClients: status !== null && status.activeClients !== undefined
        ? Number(status.activeClients) : 0
    readonly property bool streaming: daemonRunning && activeClients > 0
    readonly property bool evdiPresent: status === null || status.evdiPresent !== false
    readonly property bool evdiConnected: status !== null && status.evdiConnected === true
    readonly property string evdiOutput: status && status.evdiOutput ? String(status.evdiOutput) : "EVDI"
    readonly property string primaryOutput: status && status.primaryOutput ? String(status.primaryOutput) : "Primary"

    readonly property color statusColor: streaming ? Theme.primary
        : daemonRunning ? Theme.secondary
        : Theme.outlineVariant

    readonly property string currentDimsText: {
        if (resolutionPreset !== "custom") return resolutionPreset.replace("x", "×")
        return customWidth + "×" + customHeight
    }

    readonly property string statusSummary: {
        if (streaming)
            return activeClients + (activeClients === 1 ? " client" : " clients") + " · " + currentDimsText + " @ " + refreshRate + " Hz · " + bitrateMbps + " Mbps"
        if (daemonRunning)
            return "Ready · " + currentDimsText + " @ " + refreshRate + " Hz · " + bitrateMbps + " Mbps"
        return "Stopped · " + currentDimsText + " @ " + refreshRate + " Hz"
    }

    property bool showMore: false

    readonly property var resolutionOptions: [
        "1680×1188 (Pad 7:5 Crisp)",
        "1980×2800 (Pad Portrait)",
        "2800×1980 (Pad Landscape)",
        "1400×990 (Pad 7:5 Compact)",
        "1920×1080 (1080p 16:9)",
        "1920×1200 (WUXGA 16:10)",
        "2560×1440 (1440p 16:9)",
        "2560×1600 (WQXGA 16:10)",
        "1280×800 (WXGA 16:10)",
        "Custom (" + customWidth + "×" + customHeight + ")"
    ]
    readonly property var resolutionValues: [
        "1680x1188",
        "1980x2800",
        "2800x1980",
        "1400x990",
        "1920x1080",
        "1920x1200",
        "2560x1440",
        "2560x1600",
        "1280x800",
        "custom"
    ]

    readonly property var encoderOptions: [
        "x264 (H.264 SW)",
        "Auto (H.264 HW)",
        "VAAPI (H.264)",
        "NVENC (H.264)",
        "HEVC Auto (HW)",
        "HEVC VAAPI",
        "HEVC NVENC",
        "HEVC x265 (SW)"
    ]
    readonly property var encoderValues: [
        "x264",
        "auto",
        "vaapi",
        "nvenc",
        "hevc-auto",
        "hevc-vaapi",
        "hevc-nvenc",
        "hevc-x265"
    ]

    readonly property var scaleOptions: ["1.0×", "1.2×", "1.25×", "1.5×", "1.75×", "2.0×"]
    readonly property var scaleValues: ["1.0", "1.2", "1.25", "1.5", "1.75", "2.0"]

    readonly property var transformOptions: ["0° Normal", "90° CCW", "180°", "270° CCW"]
    readonly property var transformValues: ["normal", "90", "180", "270"]

    readonly property var alignOptions: ["Center", "Start (Top/Left)", "End (Bottom/Right)"]
    readonly property var alignValues: ["center", "start", "end"]

    function savedSetting(key, fallback) {
        try {
            if (pluginService && pluginService.loadPluginData) {
                var value = pluginService.loadPluginData("orbiscreen", key, fallback)
                return value === undefined || value === null ? fallback : value
            }
        } catch (e) {}
        return pluginData && pluginData[key] !== undefined && pluginData[key] !== null
            ? pluginData[key] : fallback
    }

    function saveSetting(key, value) {
        if (pluginService && pluginService.savePluginData)
            pluginService.savePluginData("orbiscreen", key, value)
    }

    function setDaemonPower(on) {
        saveSetting("desiredState", on ? "running" : "stopped")
        saveSetting("powerNonce", String(Date.now()))
    }

    function triggerRestart() {
        saveSetting("desiredState", "running")
        saveSetting("restartNonce", String(Date.now()))
    }

    function triggerLayoutReapply() {
        saveSetting("layoutNonce", String(Date.now()))
    }

    function loadSettings() {
        resolutionPreset = String(savedSetting("resolutionPreset", "1680x1188"))
        customWidth = String(savedSetting("customWidth", "1680"))
        customHeight = String(savedSetting("customHeight", "1188"))
        refreshRate = String(savedSetting("refreshRate", "90"))
        fallbackRefreshRate = String(savedSetting("fallbackRefreshRate", "60"))
        bitrateMbps = Number(savedSetting("bitrateMbps", 50)) || 50
        encoder = String(savedSetting("encoder", "x264"))
        captureBackend = String(savedSetting("captureBackend", "auto"))
        attachSide = String(savedSetting("attachSide", "left"))
        attachAlign = String(savedSetting("attachAlign", "center"))
        displayScale = String(savedSetting("scale", "1.2"))
        displayTransform = String(savedSetting("transform", "normal"))
        showStatusText = savedSetting("showStatusText", false) === true
    }

    function loadStatus() {
        try {
            var s = pluginService.loadPluginState("orbiscreen", "status", null)
            if (s) root.status = s
        } catch (e) {}
    }

    Component.onCompleted: {
        root.loadSettings()
        root.loadStatus()
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: root.loadStatus()
    }

    Connections {
        target: root
        function onPluginDataChanged() {
            if (root.pluginData && Object.keys(root.pluginData).length > 0)
                Qt.callLater(root.loadSettings)
        }
    }

    Connections {
        target: root.pluginService
        enabled: root.pluginService !== null
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === "orbiscreen")
                Qt.callLater(root.loadSettings)
        }
        function onPluginStateChanged(changedPluginId) {
            if (changedPluginId === "orbiscreen")
                root.loadStatus()
        }
    }

    // --- Shared bar visual: Dual-display icon inside a status ring ---
    component DisplayStatusIcon: Item {
        id: icon
        required property real iconSize
        property bool running: root.daemonRunning
        property bool streaming: root.streaming

        width: iconSize
        height: iconSize

        Canvas {
            id: ring
            anchors.fill: parent
            property real ringWidth: icon.iconSize >= 48 ? Math.max(3, icon.iconSize * 0.055) : 2
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                var cx = width / 2, cy = height / 2
                var r = Math.min(width, height) / 2 - ringWidth / 2
                if (r <= 0) return
                ctx.lineWidth = ringWidth
                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                ctx.strokeStyle = icon.streaming ? Theme.primary
                    : icon.running ? Theme.secondary
                    : Theme.outlineVariant
                ctx.globalAlpha = icon.streaming ? 1 : icon.running ? 0.85 : 0.45
                ctx.stroke()
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Component.onCompleted: requestPaint()
            Connections {
                target: icon
                function onRunningChanged() { ring.requestPaint() }
                function onStreamingChanged() { ring.requestPaint() }
            }
        }

        Image {
            anchors.centerIn: parent
            width: Math.round(icon.iconSize * 0.68)
            height: width
            source: root.pluginDir + "assets/orbiscreen-icon.svg"
            fillMode: Image.PreserveAspectFit
            opacity: icon.running ? 1 : 0.45
            smooth: true
            sourceSize.width: Math.max(width * 2, 48)
            sourceSize.height: Math.max(height * 2, 48)
        }
    }

    component SideSlot: Rectangle {
        id: slot
        required property string sideId
        required property string label
        required property string selectedSide
        required property bool active
        signal picked(string side)
        readonly property bool isSelected: selectedSide === sideId

        radius: Theme.cornerRadius
        color: isSelected
            ? (active ? Theme.primary : Theme.surfaceContainerHighest)
            : (slotArea.containsMouse ? Theme.surfaceHover : Theme.surfaceContainerHigh)
        border.width: isSelected ? 2 : 1
        border.color: isSelected
            ? (active ? Theme.primary : Theme.outline)
            : Theme.outlineVariant

        StyledText {
            anchors.centerIn: parent
            text: slot.label
            font.pixelSize: Theme.fontSizeSmall - 1
            font.weight: slot.isSelected ? Font.Bold : Font.Medium
            color: slot.isSelected
                ? (slot.active ? Theme.primaryText : Theme.surfaceText)
                : Theme.surfaceVariantText
        }

        MouseArea {
            id: slotArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: slot.picked(slot.sideId)
        }
    }

    // --- Interactive side-attachment selector diagram ---
    component SideAttachmentMap: Item {
        id: mapRoot
        width: parent.width
        height: 126

        property string selectedSide: root.attachSide
        property bool active: root.daemonRunning
        signal sideSelected(string side)

        // Top slot
        SideSlot {
            sideId: "top"
            label: "Top"
            selectedSide: mapRoot.selectedSide
            active: mapRoot.active
            width: 84
            height: 26
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            onPicked: side => mapRoot.sideSelected(side)
        }

        // Bottom slot
        SideSlot {
            sideId: "bottom"
            label: "Bottom"
            selectedSide: mapRoot.selectedSide
            active: mapRoot.active
            width: 84
            height: 26
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            onPicked: side => mapRoot.sideSelected(side)
        }

        // Center primary display
        Rectangle {
            id: primaryBox
            width: 112
            height: 60
            anchors.centerIn: parent
            radius: Theme.cornerRadius
            color: Theme.surfaceContainer
            border.width: 1.5
            border.color: Theme.outline

            Column {
                anchors.centerIn: parent
                spacing: 2
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.primaryOutput
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Bold
                    color: Theme.surfaceText
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Primary"
                    font.pixelSize: Theme.fontSizeSmall - 2
                    color: Theme.surfaceVariantText
                }
            }
        }

        // Left slot
        SideSlot {
            sideId: "left"
            label: "Left"
            selectedSide: mapRoot.selectedSide
            active: mapRoot.active
            width: 66
            height: 54
            anchors.right: primaryBox.left
            anchors.rightMargin: 8
            anchors.verticalCenter: primaryBox.verticalCenter
            onPicked: side => mapRoot.sideSelected(side)
        }

        // Right slot
        SideSlot {
            sideId: "right"
            label: "Right"
            selectedSide: mapRoot.selectedSide
            active: mapRoot.active
            width: 66
            height: 54
            anchors.left: primaryBox.right
            anchors.leftMargin: 8
            anchors.verticalCenter: primaryBox.verticalCenter
            onPicked: side => mapRoot.sideSelected(side)
        }
    }

    component QuickToggle: Row {
        id: qt
        required property string label
        required property bool checked
        signal toggled(bool on)
        width: parent.width
        spacing: Theme.spacingM

        StyledText {
            width: parent.width - toggle.width - parent.spacing
            text: qt.label
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
        }
        DToggle {
            id: toggle
            anchors.verticalCenter: parent.verticalCenter
            checked: qt.checked
            onToggled: isChecked => qt.toggled(isChecked)
        }
    }

    component QuickChipRow: Column {
        id: chipRow
        required property string label
        required property var labels
        required property var values
        required property string currentValue
        signal selected(string value)
        width: parent.width
        spacing: Theme.spacingXS

        StyledText {
            text: chipRow.label
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeSmall
        }

        Row {
            width: parent.width
            spacing: Theme.spacingXS
            Repeater {
                model: chipRow.values.length
                Rectangle {
                    required property int index
                    readonly property string val: chipRow.values[index]
                    readonly property bool isCurrent: chipRow.currentValue === val
                    width: (parent.width - parent.spacing * (chipRow.values.length - 1)) / chipRow.values.length
                    height: 28
                    radius: Theme.cornerRadius
                    color: isCurrent
                        ? Theme.primary
                        : (chipArea.containsMouse ? Theme.surfaceHover : Theme.surfaceContainerHigh)
                    border.width: 1
                    border.color: isCurrent ? Theme.primary : Theme.outlineVariant

                    StyledText {
                        anchors.centerIn: parent
                        text: chipRow.labels[index]
                        font.pixelSize: Theme.fontSizeSmall - 1
                        font.weight: isCurrent ? Font.Bold : Font.Medium
                        color: isCurrent ? Theme.primaryText : Theme.surfaceText
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: chipRow.selected(val)
                    }
                }
            }
        }
    }

    // --- Bar pills ---
    horizontalBarPill: Component {
        Row {
            spacing: root.showStatusText ? Theme.spacingXS : 0
            DisplayStatusIcon {
                id: displayIcon
                iconSize: Math.max(20, Math.min(root.widgetThickness - 4, root.iconSizeLarge + 2))
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                visible: root.showStatusText
                text: root.streaming ? (root.refreshRate + "Hz") : root.daemonRunning ? "On" : "Off"
                color: root.daemonRunning ? Theme.surfaceText : Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Item {
            implicitWidth: displayIconV.width
            implicitHeight: displayIconV.height
            DisplayStatusIcon {
                id: displayIconV
                iconSize: Math.max(20, Math.min(root.widgetThickness - 4, root.iconSizeLarge + 2))
            }
        }
    }

    // --- Popout ---
    popoutWidth: 360
    popoutHeight: root.showMore ? 690 : 475
    popoutContent: Component {
        PopoutComponent {
            id: popout
            headerText: "Orbiscreen"
            showCloseButton: true
            closePopout: function () { popout.visible = false }

            Column {
                width: parent.width - Theme.spacingM * 2
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.spacingM

                // Interactive attachment diagram
                SideAttachmentMap {
                    selectedSide: root.attachSide
                    active: root.daemonRunning
                    onSideSelected: side => {
                        root.attachSide = side
                        root.saveSetting("attachSide", side)
                    }
                }

                // Live status line
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.statusSummary
                    color: root.streaming ? Theme.primary : Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }

                StyledText {
                    visible: !root.evdiPresent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: "EVDI kernel module not loaded (modprobe evdi initial_device_count=1)"
                    color: Theme.warning
                    font.pixelSize: Theme.fontSizeSmall
                }

                // Master power toggle
                QuickToggle {
                    label: "Virtual display (" + root.evdiOutput + ")"
                    checked: root.daemonRunning
                    onToggled: on => root.setDaemonPower(on)
                }

                // Resolution dropdown
                DDropdown {
                    width: parent.width
                    text: "Resolution"
                    currentValue: root.resolutionPreset
                    options: root.resolutionOptions
                    optionValues: root.resolutionValues
                    downKeyOpens: false
                    onValueChanged: newVal => {
                        root.resolutionPreset = newVal
                        root.saveSetting("resolutionPreset", newVal)
                    }
                }

                // Refresh rate selector
                QuickChipRow {
                    label: "Refresh rate"
                    labels: ["30 Hz", "60 Hz", "90 Hz", "120 Hz"]
                    values: ["30", "60", "90", "120"]
                    currentValue: root.refreshRate
                    onSelected: val => {
                        root.refreshRate = val
                        root.saveSetting("refreshRate", val)
                    }
                }

                // Bitrate slider
                Column {
                    width: parent.width
                    spacing: Theme.spacingXS

                    Row {
                        width: parent.width
                        StyledText {
                            width: parent.width - popoutBitrateText.width
                            text: "Bitrate"
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        StyledText {
                            id: popoutBitrateText
                            text: (popoutBitrateSlider ? popoutBitrateSlider.value : root.bitrateMbps) + " Mbps"
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    DSlider {
                        id: popoutBitrateSlider
                        width: parent.width
                        minimum: 5
                        maximum: 100
                        step: 5
                        value: root.bitrateMbps
                        unit: " Mbps"
                        wheelEnabled: false
                        upDownKeysStep: false
                        onSliderDragFinished: finalValue => {
                            root.bitrateMbps = finalValue
                            root.saveSetting("bitrateMbps", finalValue)
                        }
                        Connections {
                            target: root
                            function onBitrateMbpsChanged() {
                                if (!popoutBitrateSlider.isDragging)
                                    popoutBitrateSlider.value = root.bitrateMbps
                            }
                        }
                    }
                }

                // Expandable advanced controls (matching Magic Options gear pattern)
                Column {
                    visible: root.showMore
                    width: parent.width
                    spacing: Theme.spacingS

                    DDropdown {
                        width: parent.width
                        text: "Encoder / Codec"
                        currentValue: root.encoder
                        options: root.encoderOptions
                        optionValues: root.encoderValues
                        downKeyOpens: false
                        onValueChanged: newVal => {
                            root.encoder = newVal
                            root.saveSetting("encoder", newVal)
                        }
                    }

                    DDropdown {
                        width: parent.width
                        text: "Scale"
                        currentValue: root.displayScale
                        options: root.scaleOptions
                        optionValues: root.scaleValues
                        downKeyOpens: false
                        onValueChanged: newVal => {
                            root.displayScale = newVal
                            root.saveSetting("scale", newVal)
                        }
                    }

                    DDropdown {
                        width: parent.width
                        text: "Rotation"
                        currentValue: root.displayTransform
                        options: root.transformOptions
                        optionValues: root.transformValues
                        downKeyOpens: false
                        onValueChanged: newVal => {
                            root.displayTransform = newVal
                            root.saveSetting("transform", newVal)
                        }
                    }

                    DDropdown {
                        width: parent.width
                        text: "Edge alignment"
                        currentValue: root.attachAlign
                        options: root.alignOptions
                        optionValues: root.alignValues
                        downKeyOpens: false
                        onValueChanged: newVal => {
                            root.attachAlign = newVal
                            root.saveSetting("attachAlign", newVal)
                        }
                    }

                    QuickChipRow {
                        label: "Fallback refresh rate"
                        labels: ["30 Hz", "60 Hz", "90 Hz"]
                        values: ["30", "60", "90"]
                        currentValue: root.fallbackRefreshRate
                        onSelected: val => {
                            root.fallbackRefreshRate = val
                            root.saveSetting("fallbackRefreshRate", val)
                        }
                    }
                }

                // Footer action row (Re-apply layout, Restart daemon, Show more gear)
                Row {
                    width: parent.width
                    spacing: Theme.spacingXS

                    Rectangle {
                        width: (parent.width - gearBtn.width - parent.spacing * 2) / 2
                        height: Theme.iconSize + Theme.spacingXS
                        radius: Theme.cornerRadius
                        color: layoutArea.containsMouse ? Theme.surfaceHover : Theme.surfaceContainerHigh
                        border.color: Theme.outlineVariant
                        border.width: 1

                        StyledText {
                            anchors.centerIn: parent
                            text: "Snap layout"
                            font.pixelSize: Theme.fontSizeSmall - 1
                            color: Theme.surfaceText
                        }

                        MouseArea {
                            id: layoutArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.triggerLayoutReapply()
                        }
                    }

                    Rectangle {
                        width: (parent.width - gearBtn.width - parent.spacing * 2) / 2
                        height: Theme.iconSize + Theme.spacingXS
                        radius: Theme.cornerRadius
                        color: restartArea.containsMouse ? Theme.surfaceHover : Theme.surfaceContainerHigh
                        border.color: Theme.outlineVariant
                        border.width: 1

                        StyledText {
                            anchors.centerIn: parent
                            text: "Restart"
                            font.pixelSize: Theme.fontSizeSmall - 1
                            color: Theme.surfaceText
                        }

                        MouseArea {
                            id: restartArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.triggerRestart()
                        }
                    }

                    Rectangle {
                        id: gearBtn
                        width: Theme.iconSize + Theme.spacingXS
                        height: width
                        radius: Theme.cornerRadius
                        color: gearArea.containsMouse ? Theme.surfaceHover : Theme.surfaceContainerHigh
                        border.color: Theme.outlineVariant
                        border.width: 1

                        DIcon {
                            anchors.centerIn: parent
                            name: "settings"
                            size: Theme.iconSizeSmall
                            color: root.showMore ? Theme.primary : Theme.surfaceVariantText
                        }

                        MouseArea {
                            id: gearArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.showMore = !root.showMore
                        }
                    }
                }
            }
        }
    }
}
