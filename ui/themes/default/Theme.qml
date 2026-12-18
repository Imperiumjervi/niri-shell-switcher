import QtQuick
import QtQuick.Layouts

Item {
    id: themeRoot
    focus: true

    property var shells: []
    property string activeShell: ""
    property var uiConfig: ({
        theme: "default",
        backgroundMode: "solid",
        backgroundColor: "#000000",
        backgroundPath: ""
    })

    signal shellSelected(string shellId)
    signal cancelled()

    property int selectedIndex: 0

    function syncInitialIndex() {
        for (var i = 0; i < shells.length; i++) {
            if (shells[i].active) {
                selectedIndex = i
                return
            }
        }
        selectedIndex = 0
    }

    function moveSelection(delta) {
        if (shells.length === 0) return
        selectedIndex = (selectedIndex + delta + shells.length) % shells.length
    }

    function activateCurrent() {
        if (shells.length === 0) return
        var item = shells[selectedIndex]
        if (item && item.id) {
            shellSelected(item.id)
        }
    }

    function toFileUrl(p) {
        if (!p || p.length === 0) return ""
        if (p.startsWith("file://")) return p
        return "file://" + p
    }

    onShellsChanged: syncInitialIndex()
    Component.onCompleted: syncInitialIndex()

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            moveSelection(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            moveSelection(1)
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            activateCurrent()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            cancelled()
            event.accepted = true
        }
    }

    // Fondo solido base
    Rectangle {
        anchors.fill: parent
        color: uiConfig.backgroundColor || "#000000"
    }

    // Fondo imagen opcional
    Image {
        anchors.fill: parent
        visible: uiConfig.backgroundMode === "image" && (uiConfig.backgroundPath || "").length > 0
        source: visible ? toFileUrl(uiConfig.backgroundPath) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }

    // Fondo video opcional (Loader condicional; si QtMultimedia falla, queda el fondo solido)
    Loader {
        id: videoLoader
        anchors.fill: parent
        active: uiConfig.backgroundMode === "video" && (uiConfig.backgroundPath || "").length > 0
        source: active ? Qt.resolvedUrl("VideoBg.qml") : ""
        onLoaded: {
            if (item) {
                item.videoSource = Qt.binding(function() { return toFileUrl(uiConfig.backgroundPath) })
            }
        }
    }

    // Velo sutil para legibilidad sobre fondos con imagen/video
    Rectangle {
        anchors.fill: parent
        color: "#55000000"
        visible: uiConfig.backgroundMode === "image" || uiConfig.backgroundMode === "video"
    }

    // Panel lateral translucido estilo GRUB limpio
    Rectangle {
        id: sidePanel
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: bottomBar.top
        anchors.leftMargin: 56
        anchors.topMargin: 56
        anchors.bottomMargin: 32
        width: Math.min(520, parent.width - 112)
        radius: 14
        color: "#cc0c0d12"
        border.color: "#33ffffff"
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "niri-shell-switcher"
                    color: "#f3f4f6"
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "Selecciona el entorno de escritorio"
                    color: "#9ca3af"
                    font.pixelSize: 13
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#22ffffff"
            }

            ListView {
                id: listView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 10
                model: themeRoot.shells
                currentIndex: themeRoot.selectedIndex

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: index === themeRoot.selectedIndex

                    width: listView.width
                    height: 76
                    radius: 10
                    color: isSelected ? "#30ffffff" : (mouseArea.containsMouse ? "#18ffffff" : "#0effffff")
                    border.color: isSelected ? "#aaf3f4f6" : "#1affffff"
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 14

                        Image {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            source: themeRoot.toFileUrl(row.modelData.icon || "")
                            sourceSize.width: 80
                            sourceSize.height: 80
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: row.modelData.displayName || row.modelData.id
                                    color: "#f9fafb"
                                    font.pixelSize: 16
                                    font.weight: isSelected ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: !!row.modelData.active
                                    color: "#264ade80"
                                    border.color: "#804ade80"
                                    border.width: 1
                                    radius: 5
                                    implicitWidth: badgeText.implicitWidth + 12
                                    implicitHeight: badgeText.implicitHeight + 4

                                    Text {
                                        id: badgeText
                                        anchors.centerIn: parent
                                        text: "ACTIVA"
                                        color: "#86efac"
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.description || row.modelData.runtime || ""
                                color: "#9ca3af"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: mouseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: themeRoot.selectedIndex = row.index
                        onClicked: {
                            themeRoot.selectedIndex = row.index
                            themeRoot.activateCurrent()
                        }
                    }
                }
            }
        }
    }

    // Barra inferior con atajos e info
    Rectangle {
        id: bottomBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 44
        color: "#cc08090c"
        border.color: "#1fffffff"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 56
            anchors.rightMargin: 56

            Text {
                text: "↑/↓ o j/k: navegar   ·   Enter: cambiar   ·   Esc: cancelar"
                color: "#9ca3af"
                font.pixelSize: 12
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "Activa: " + (themeRoot.activeShell || "ninguna") + "   ·   Tema: " + (uiConfig.theme || "default")
                color: "#d1d5db"
                font.pixelSize: 12
            }
        }
    }
}
