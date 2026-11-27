import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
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

    // Last status JSON from screen-config.sh, shared with the widget via plugin state.
    property var status: null
    property bool prevEvdiConnected: false
    property bool pendingApply: false
    property bool pendingForceRestart: false
    property string lastHandledRestartNonce: ""
    property string lastHandledPowerNonce: ""
    property string lastHandledLayoutNonce: ""
    property string lastSettingsSignature: ""
    property bool initialSyncDone: false

    readonly property var defaults: ({
        resolutionPreset: "1680x1188",
        customWidth: "1680",
        customHeight: "1188",
        refreshRate: "90",
        fallbackRefreshRate: "60",
        bitrateMbps: 50,
        encoder: "x264",
        captureBackend: "auto",
        attachSide: "left",
        attachAlign: "center",
        scale: "1.2",
        transform: "normal",
        primaryOutput: "",
        signalingPort: "8788",
        mdnsAdvertise: true,
        autoStart: false,
        showStatusText: false,
        desiredState: "preserve"
    })

    function setting(key) {
        try {
            if (pluginService && pluginService.loadPluginData) {
                var val = pluginService.loadPluginData("orbiscreen", key, undefined)
                if (val !== undefined && val !== null) return val
            }
        } catch (e) {}
        var v = pluginData ? pluginData[key] : undefined
        return v === undefined || v === null ? defaults[key] : v
    }

    function resolvedDimensions() {
        var preset = String(setting("resolutionPreset"))
        if (preset !== "custom" && preset.indexOf("x") > 0) {
            var parts = preset.split("x")
            var pw = parseInt(parts[0], 10)
            var ph = parseInt(parts[1], 10)
            if (!isNaN(pw) && !isNaN(ph) && pw >= 320 && ph >= 240)
                return { width: pw, height: ph }
        }
        var cw = parseInt(String(setting("customWidth")), 10)
        var ch = parseInt(String(setting("customHeight")), 10)
        return {
            width: (!isNaN(cw) && cw >= 320) ? cw : 1680,
            height: (!isNaN(ch) && ch >= 240) ? ch : 1188
        }
    }

    function settingsSignature() {
        var dims = resolvedDimensions()
        return [
            dims.width,
            dims.height,
            String(setting("refreshRate")),
            String(setting("fallbackRefreshRate")),
            String(setting("bitrateMbps")),
            String(setting("encoder")),
            String(setting("captureBackend")),
            String(setting("attachSide")),
            String(setting("attachAlign")),
            String(setting("scale")),
            String(setting("transform")),
            String(setting("primaryOutput")),
            String(setting("signalingPort")),
            setting("mdnsAdvertise") === true ? "1" : "0"
        ].join("|")
    }

    function buildEnvironment(desiredStateOverride, forceRestart) {
        var dims = resolvedDimensions()
        var state = desiredStateOverride !== undefined && desiredStateOverride !== null
            ? String(desiredStateOverride)
            : String(setting("desiredState"))
        return {
            ORBI_DESIRED_STATE: state,
            ORBI_FORCE_RESTART: forceRestart ? "1" : "0",
            ORBI_WIDTH: String(dims.width),
            ORBI_HEIGHT: String(dims.height),
            ORBI_REFRESH_HZ: String(setting("refreshRate")),
            ORBI_FALLBACK_HZ: String(setting("fallbackRefreshRate")),
            ORBI_BITRATE_MBPS: String(setting("bitrateMbps")),
            ORBI_ENCODER: String(setting("encoder")),
            ORBI_CAPTURE: String(setting("captureBackend")),
            ORBI_ATTACH_SIDE: String(setting("attachSide")),
            ORBI_ATTACH_ALIGN: String(setting("attachAlign")),
            ORBI_SCALE: String(setting("scale")),
            ORBI_TRANSFORM: String(setting("transform")),
            ORBI_PRIMARY_OUTPUT: String(setting("primaryOutput")),
            ORBI_SIGNALING_PORT: String(setting("signalingPort")),
            ORBI_MDNS: setting("mdnsAdvertise") === true ? "1" : "0"
        }
    }

    Timer {
        id: pollTimer
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: root.refreshStatus()
    }

    Process {
        id: statusProcess
        command: ["sh", root.pluginDir + "screen-config.sh", "status"]
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim()
                if (t.length === 0) return
                try {
                    var parsed = JSON.parse(t)
                    parsed.polledAt = Date.now()
                    var wasConnected = root.prevEvdiConnected
                    var nowConnected = parsed.evdiConnected === true
                    root.prevEvdiConnected = nowConnected
                    root.status = parsed
                    pluginService.savePluginState("orbiscreen", "status", parsed)

                    // Automatically snap EVDI onto the configured side whenever it connects
                    if (!wasConnected && nowConnected && !applyProcess.running)
                        root.runLayoutOnly()
                } catch (e) {}
            }
        }
        stderr: SplitParser { onRead: line => {} }
    }

    Timer {
        id: applyDebounce
        interval: 180
        repeat: false
        onTriggered: root.runApply()
    }

    property string queuedDesiredState: "preserve"

    Process {
        id: applyProcess
        command: ["sh", root.pluginDir + "screen-config.sh", "apply"]
        environment: root.buildEnvironment(root.queuedDesiredState, root.pendingForceRestart)
        stdout: SplitParser { onRead: line => {} }
        stderr: SplitParser { onRead: line => {} }
        onExited: {
            root.pendingForceRestart = false
            root.queuedDesiredState = "preserve"
            root.refreshStatus()
            if (root.pendingApply) {
                root.pendingApply = false
                applyDebounce.restart()
            }
        }
    }

    Process {
        id: layoutProcess
        command: ["sh", root.pluginDir + "screen-config.sh", "layout"]
        environment: root.buildEnvironment("preserve", false)
        stdout: SplitParser { onRead: line => {} }
        stderr: SplitParser { onRead: line => {} }
        onExited: root.refreshStatus()
    }

    function refreshStatus() {
        if (!statusProcess.running)
            statusProcess.running = true
    }

    function runLayoutOnly() {
        if (!layoutProcess.running && !applyProcess.running) {
            layoutProcess.environment = root.buildEnvironment("preserve", false)
            layoutProcess.running = true
        }
    }

    function runApply() {
        if (!applyProcess.running) {
            root.pendingApply = false
            applyProcess.environment = root.buildEnvironment(root.queuedDesiredState, root.pendingForceRestart)
            applyProcess.running = true
        } else {
            root.pendingApply = true
        }
    }

    function scheduleApply(desiredState, forceRestart) {
        if (desiredState !== undefined && desiredState !== null)
            root.queuedDesiredState = desiredState
        if (forceRestart === true)
            root.pendingForceRestart = true
        if (applyProcess.running)
            root.pendingApply = true
        applyDebounce.restart()
    }

    function handlePluginDataUpdate() {
        var restartNonce = String(setting("restartNonce") || "")
        if (restartNonce !== "" && restartNonce !== root.lastHandledRestartNonce) {
            root.lastHandledRestartNonce = restartNonce
            root.lastSettingsSignature = root.settingsSignature()
            root.scheduleApply("running", true)
            return
        }

        var layoutNonce = String(setting("layoutNonce") || "")
        if (layoutNonce !== "" && layoutNonce !== root.lastHandledLayoutNonce) {
            root.lastHandledLayoutNonce = layoutNonce
            root.runLayoutOnly()
            return
        }

        var powerNonce = String(setting("powerNonce") || "")
        if (powerNonce !== "" && powerNonce !== root.lastHandledPowerNonce) {
            root.lastHandledPowerNonce = powerNonce
            root.lastSettingsSignature = root.settingsSignature()
            root.scheduleApply(String(setting("desiredState")), false)
            return
        }

        var sig = root.settingsSignature()
        if (!root.initialSyncDone) {
            root.initialSyncDone = true
            root.lastSettingsSignature = sig
            if (root.setting("autoStart") === true) {
                root.scheduleApply("running", false)
            } else {
                root.runLayoutOnly()
            }
            return
        }

        if (sig !== root.lastSettingsSignature) {
            root.lastSettingsSignature = sig
            root.scheduleApply("preserve", false)
        }
    }

    Connections {
        target: root.pluginService
        enabled: root.pluginService !== null
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === "orbiscreen")
                Qt.callLater(root.handlePluginDataUpdate)
        }
    }

    Connections {
        target: root
        function onPluginDataChanged() {
            if (root.pluginData && Object.keys(root.pluginData).length > 0)
                Qt.callLater(root.handlePluginDataUpdate)
        }
    }

    Component.onCompleted: {
        try {
            var s = pluginService.loadPluginState("orbiscreen", "status", null)
            if (s) {
                root.status = s
                root.prevEvdiConnected = s.evdiConnected === true
            }
        } catch (e) {}
        // Record existing nonces so startup does not replay stale button clicks
        root.lastHandledRestartNonce = String(setting("restartNonce") || "")
        root.lastHandledPowerNonce = String(setting("powerNonce") || "")
        root.lastHandledLayoutNonce = String(setting("layoutNonce") || "")
        Qt.callLater(function () {
            root.refreshStatus()
            root.handlePluginDataUpdate()
        })
    }
}
