import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string projectRoot: Quickshell.env("PROJECT_ROOT") || ""
    readonly property string menuJsonPath: Quickshell.env("SWITCHER_MENU_JSON") || ""
    readonly property string resultFilePath: Quickshell.env("SWITCHER_RESULT_FILE") || ""
    readonly property string envTheme: Quickshell.env("SWITCHER_THEME") || ""
    readonly property string uiConfigPath: homeDir + "/.config/niri-shell-switcher/ui.json"

    property var shells: []
    property string activeShell: ""
    property var uiConfig: ({
        theme: "default",
        backgroundMode: "solid",
        backgroundColor: "#000000",
        backgroundPath: ""
    })

    property string chosenId: ""
    property int themeStage: 0
    property var themeCandidates: []

    function toFileUrl(p) {
        if (!p || p.length === 0) return ""
        if (p.startsWith("file://")) return p
        return "file://" + p
    }

    function computeThemeCandidates() {
        var name = envTheme.length > 0 ? envTheme : (uiConfig.theme || "default")
        var list = []
        if (homeDir.length > 0) {
            list.push(toFileUrl(homeDir + "/.config/niri-shell-switcher/themes/" + name + "/Theme.qml"))
        }
        if (projectRoot.length > 0) {
            list.push(toFileUrl(projectRoot + "/ui/themes/" + name + "/Theme.qml"))
        }
        var defUrl = Qt.resolvedUrl("../themes/default/Theme.qml").toString()
        if (list.indexOf(defUrl) === -1) {
            list.push(defUrl)
        }
        themeStage = 0
        themeCandidates = list
        if (themeCandidates.length > 0) {
            themeLoader.source = themeCandidates[0]
        }
    }

    function tryNextTheme() {
        if (themeStage + 1 < themeCandidates.length) {
            themeStage += 1
            themeLoader.source = themeCandidates[themeStage]
        }
    }

    function loadMenu() {
        if (!menuJsonPath) return
        try {
            var raw = menuFile.text()
            if (!raw || raw.trim().length === 0) return
            var parsed = JSON.parse(raw)
            if (Array.isArray(parsed)) {
                shells = parsed
            } else if (parsed && Array.isArray(parsed.shells)) {
                shells = parsed.shells
                if (parsed.activeShell) activeShell = parsed.activeShell
            }
            if (!activeShell) {
                for (var i = 0; i < shells.length; i++) {
                    if (shells[i].active) {
                        activeShell = shells[i].id
                        break
                    }
                }
            }
        } catch (e) {
            console.warn("niri-shell-switcher: error leyendo menu.json:", e)
        }
    }

    function loadUiConfig() {
        var cfg = {
            theme: "default",
            backgroundMode: "solid",
            backgroundColor: "#000000",
            backgroundPath: ""
        }
        try {
            var raw = configFile.text()
            if (raw && raw.trim().length > 0) {
                var parsed = JSON.parse(raw)
                if (parsed.theme) cfg.theme = String(parsed.theme)
                if (parsed.backgroundMode) cfg.backgroundMode = String(parsed.backgroundMode)
                if (parsed.backgroundColor) cfg.backgroundColor = String(parsed.backgroundColor)
                if (parsed.backgroundPath) cfg.backgroundPath = String(parsed.backgroundPath)
            }
        } catch (e) {
            console.warn("niri-shell-switcher: usando defaults en ui.json:", e)
        }
        uiConfig = cfg
    }

    FileView {
        id: menuFile
        path: root.menuJsonPath
        blockLoading: true
    }

    FileView {
        id: configFile
        path: root.uiConfigPath
        blockLoading: true
    }

    Process {
        id: writer
        onExited: Qt.quit()
    }

    function commitSelection(shellId) {
        if (!shellId || writer.running) return
        root.chosenId = shellId
        if (!resultFilePath) {
            Qt.quit()
            return
        }
        writer.command = ["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"", "_", shellId, resultFilePath]
        writer.running = true
    }

    Component.onCompleted: {
        loadMenu()
        loadUiConfig()
        computeThemeCandidates()
    }

    PanelWindow {
        id: win
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "niri-shell-switcher"
        exclusionMode: ExclusionMode.Ignore
        color: root.uiConfig.backgroundColor || "#000000"

        Loader {
            id: themeLoader
            anchors.fill: parent
            focus: true

            onStatusChanged: {
                if (status === Loader.Error) {
                    console.warn("niri-shell-switcher: fallo tema:", source)
                    root.tryNextTheme()
                } else if (status === Loader.Ready && item) {
                    item.forceActiveFocus()
                }
            }

            onLoaded: {
                if (!item) return
                item.shells = Qt.binding(function() { return root.shells })
                item.activeShell = Qt.binding(function() { return root.activeShell })
                item.uiConfig = Qt.binding(function() { return root.uiConfig })
                item.forceActiveFocus()
            }
        }

        Connections {
            target: themeLoader.item
            ignoreUnknownSignals: true
            function onShellSelected(shellId) {
                root.commitSelection(shellId)
            }
            function onCancelled() {
                Qt.quit()
            }
        }
    }
}
