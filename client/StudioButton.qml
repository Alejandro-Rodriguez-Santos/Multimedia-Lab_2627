import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property bool accent: false
    implicitHeight: 40
    leftPadding: 18
    rightPadding: 18
    contentItem: Text {
        text: control.text
        color: !control.enabled ? "#526079" : control.accent ? "#10221f" : "#dfe6f3"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 10
        color: control.accent ? (control.hovered ? "#a5f6de" : "#76dfbf") : (control.hovered ? "#2b3650" : "#1c263b")
        opacity: control.enabled ? 1 : 0.55
        border.color: control.accent ? "transparent" : "#303d55"
    }
}
