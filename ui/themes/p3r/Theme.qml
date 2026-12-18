import QtQuick
import QtQuick.Layouts

Item {
    id: themeRoot
    focus: true

    property var shells: []
    property string activeShell: ""
    property var uiConfig: ({
        theme: "p3r",
        backgroundMode: "solid",
        backgroundColor: "#03102B",
        backgroundPath: ""
    })

    signal shellSelected(string shellId)
    signal cancelled()

    property int selectedIndex: 0
    readonly property var currentItem: (shells && shells.length > 0 && selectedIndex >= 0 && selectedIndex < shells.length)
        ? shells[selectedIndex] : null
    readonly property var activeItem: {
        if (!shells) return null
        for (var i = 0; i < shells.length; i++) {
            if (shells[i].active || shells[i].id === activeShell) return shells[i]
        }
        return null
    }

    function syncInitialIndex() {
        for (var i = 0; i < shells.length; i++) {
            if (shells[i].active || shells[i].id === activeShell) {
                selectedIndex = i
                return
            }
        }
        selectedIndex = 0
    }

    function moveSelection(delta) {
        if (!shells || shells.length === 0) return
        selectedIndex = (selectedIndex + delta + shells.length) % shells.length
    }

    function activateCurrent() {
        if (!currentItem || !currentItem.id) return
        shellSelected(currentItem.id)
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
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            activateCurrent()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            cancelled()
            event.accepted = true
        }
    }

    // Fallback: degradado azul sumergido P3R si no hay video/imagen o falla la carga
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#03102B" }
            GradientStop { position: 0.52; color: "#07317A" }
            GradientStop { position: 1.0; color: "#041B47" }
        }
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

    // Fondo video en bucle silencioso (Loader condicional; sin crash si falta QtMultimedia)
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

    // Sombreado sutil del lado derecho para legibilidad sobre fondos personalizados
    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: parent.width * 0.62
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#0003102B" }
            GradientStop { position: 0.45; color: "#5503102B" }
            GradientStop { position: 1.0; color: "#AA020B20" }
        }
    }

    // Placa superior izquierda estilo P3R (blanca con borde negro fino)
    Item {
        id: activePlaque
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 44
        anchors.topMargin: 36
        width: plaqueRow.implicitWidth + 36
        height: 58
        rotation: -2.2

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 5
            anchors.topMargin: 5
            color: "#D0040B1A"
        }

        Rectangle {
            anchors.fill: parent
            color: "#F8FBFF"
            border.color: "#050914"
            border.width: 2

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 7
                color: "#1CA7FF"
            }

            RowLayout {
                id: plaqueRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 18
                spacing: 12

                ColumnLayout {
                    spacing: 0
                    Text {
                        text: "ACTIVE SHELL"
                        color: "#0A5EB8"
                        font.pixelSize: 10
                        font.bold: true
                        font.italic: true
                        font.letterSpacing: 1.8
                    }
                    RowLayout {
                        spacing: 8
                        Text {
                            text: (themeRoot.activeItem ? (themeRoot.activeItem.displayName || themeRoot.activeItem.id) : (themeRoot.activeShell || "NONE")).toUpperCase()
                            color: "#060B18"
                            font.pixelSize: 20
                            font.bold: true
                            font.italic: true
                            font.letterSpacing: 0.8
                        }
                        Text {
                            visible: !!(themeRoot.activeItem && themeRoot.activeItem.runtime)
                            text: themeRoot.activeItem ? ("/ " + themeRoot.activeItem.runtime) : ""
                            color: "#3B4A66"
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }
                }
            }
        }
    }

    // Menu central desplazado ligeramente a la derecha con inclinacion P3R
    Item {
        id: menuStage
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Math.max(56, parent.width * 0.08)
        anchors.verticalCenterOffset: -18
        width: Math.min(540, parent.width * 0.48)
        height: Math.min(parent.height * 0.62, Math.max(180, menuColumn.implicitHeight + 24))
        rotation: -4.5

        Column {
            id: menuColumn
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            width: parent.width
            spacing: 14

            Repeater {
                model: themeRoot.shells

                Item {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: index === themeRoot.selectedIndex
                    readonly property bool isActive: !!(modelData.active || modelData.id === themeRoot.activeShell)
                    readonly property string labelText: (modelData.displayName || modelData.id || "").toUpperCase()

                    width: menuColumn.width
                    height: isSelected ? 74 : 58
                    x: isSelected ? -18 : 0
                    scale: isSelected ? 1.05 : 1.0
                    transformOrigin: Item.Right

                    Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                    // Placa slash diagonal roja/carmin con filo fucsia/blanco para el item seleccionado
                    Item {
                        anchors.fill: parent
                        visible: entry.isSelected
                        opacity: entry.isSelected ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(
                                1, -0.22, 0, 0,
                                0,  1,    0, 0,
                                0,  0,    1, 0,
                                0,  0,    0, 1
                            )
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.topMargin: 6
                            color: "#CC040918"
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: -5
                            anchors.topMargin: -3
                            color: "#FF2A7A"
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "#D9163B"
                            border.color: "#FFFFFF"
                            border.width: 2
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 10
                            color: "#FFFFFF"
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: entry.isSelected ? 26 : 16
                        anchors.rightMargin: 20
                        spacing: 14

                        Image {
                            visible: (entry.modelData.icon || "").length > 0
                            Layout.preferredWidth: entry.isSelected ? 32 : 24
                            Layout.preferredHeight: entry.isSelected ? 32 : 24
                            source: visible ? themeRoot.toFileUrl(entry.modelData.icon) : ""
                            sourceSize.width: 64
                            sourceSize.height: 64
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: entry.isSelected ? 1.0 : 0.82
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 3
                                anchors.verticalCenterOffset: 3
                                text: entry.labelText
                                color: entry.isSelected ? "#5A0416" : "#03122E"
                                font.pixelSize: entry.isSelected ? 38 : 30
                                font.bold: true
                                font.italic: true
                                font.letterSpacing: 1.8
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: entry.labelText
                                color: entry.isSelected ? "#FFFFFF" : (mouseArea.containsMouse ? "#9CEEFF" : "#49DCFF")
                                font.pixelSize: entry.isSelected ? 38 : 30
                                font.bold: true
                                font.italic: true
                                font.letterSpacing: 1.8
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                        }

                        Rectangle {
                            visible: entry.isActive
                            color: entry.isSelected ? "#FFFFFF" : "#331CA7FF"
                            border.color: entry.isSelected ? "#050914" : "#8049DCFF"
                            border.width: 1
                            implicitWidth: activeBadgeText.implicitWidth + 14
                            implicitHeight: activeBadgeText.implicitHeight + 6

                            Text {
                                id: activeBadgeText
                                anchors.centerIn: parent
                                text: "ACTIVE"
                                color: entry.isSelected ? "#D9163B" : "#B8F2FF"
                                font.pixelSize: 10
                                font.bold: true
                                font.italic: true
                                font.letterSpacing: 1.2
                            }
                        }
                    }

                    MouseArea {
                        id: mouseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: themeRoot.selectedIndex = entry.index
                        onClicked: {
                            themeRoot.selectedIndex = entry.index
                            themeRoot.activateCurrent()
                        }
                    }
                }
            }
        }
    }

    // Pie inferior derecho: contexto dinamico + leyenda de controles
    ColumnLayout {
        id: footerBlock
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 48
        anchors.bottomMargin: 34
        spacing: 8
        width: Math.min(540, parent.width * 0.55)

        Text {
            Layout.alignment: Qt.AlignRight
            text: themeRoot.currentItem
                ? ("Switch to " + (themeRoot.currentItem.displayName || themeRoot.currentItem.id))
                : "Select a shell"
            color: "#FFFFFF"
            font.pixelSize: 19
            font.bold: true
            font.italic: true
            font.letterSpacing: 0.6
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Rectangle { Layout.fillWidth: true; height: 2; color: "#49DCFF" }
            Rectangle { width: 90; height: 2; color: "#FFFFFF" }
        }

        Text {
            Layout.alignment: Qt.AlignRight
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: themeRoot.currentItem
                ? (themeRoot.currentItem.description || themeRoot.currentItem.runtime || "")
                : ""
            color: "#CBEBFF"
            font.pixelSize: 13
        }

        Rectangle {
            Layout.alignment: Qt.AlignRight
            color: "#B0030D24"
            border.color: "#5549DCFF"
            border.width: 1
            implicitWidth: hintText.implicitWidth + 24
            implicitHeight: hintText.implicitHeight + 10

            Text {
                id: hintText
                anchors.centerIn: parent
                text: "[↑/↓ · j/k] Navigate   [Enter] Confirm   [Esc] Close"
                color: "#E2F4FF"
                font.pixelSize: 12
                font.bold: true
                font.letterSpacing: 0.5
            }
        }
    }
}
