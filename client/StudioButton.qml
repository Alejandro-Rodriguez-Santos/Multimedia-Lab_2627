import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property bool accent: false
    implicitHeight: 34
    leftPadding: 12
    rightPadding: 12
    contentItem: Text {
        text: control.text
        color: !control.enabled ? "#565f89" : control.accent ? "#13141c" : "#b4bee6"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 2
        color: control.accent ? (control.hovered ? "#9bb8fa" : "#7aa2f7") : (control.hovered ? "#292e42" : "#1a1b26")
        opacity: control.enabled ? 1 : 0.55
        border.color: control.accent ? "#7aa2f7" : "#414868"
    }
}
