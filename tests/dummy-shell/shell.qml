import Quickshell
import QtQuick

ShellRoot {
    PanelWindow {
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: 28
        color: "#1e1e2e"

        Text {
            anchors.centerIn: parent
            text: "niri-shell-switcher :: DUMMY SHELL ACTIVA"
            color: "#cdd6f4"
            font.pixelSize: 13
            font.bold: true
        }
    }
}
