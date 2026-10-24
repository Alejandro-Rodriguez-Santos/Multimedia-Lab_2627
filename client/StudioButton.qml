import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property bool accent: false
    implicitHeight: 38
    leftPadding: 16
    rightPadding: 16
    contentItem: Text {
        text: control.text
        color: !control.enabled ? "#666666" : control.accent ? "#07150d" : "#f4f4f4"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: height / 2
        color: control.accent ? (control.hovered ? "#3be477" : "#1ed760") : (control.hovered ? "#333333" : "#242424")
        opacity: control.enabled ? 1 : 0.55
        border.color: "transparent"
    }
}
