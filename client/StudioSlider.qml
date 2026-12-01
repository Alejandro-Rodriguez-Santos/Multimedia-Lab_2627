import QtQuick
import QtQuick.Controls.Basic

Slider {
    id: control
    implicitHeight: horizontal ? 28 : 160
    implicitWidth: horizontal ? 160 : 40
    background: Rectangle {
        x: control.horizontal ? control.leftPadding : (control.width - width) / 2
        y: control.horizontal ? (control.height - height) / 2 : control.topPadding
        width: control.horizontal ? control.availableWidth : 5
        height: control.horizontal ? 5 : control.availableHeight
        radius: 0; color: "#414868"
        Rectangle {
            width: control.horizontal ? parent.width * control.position : parent.width
            height: control.horizontal ? parent.height : parent.height * control.position
            y: control.horizontal ? 0 : parent.height - height
            radius: 0; color: "#7aa2f7"
        }
    }
    handle: Rectangle {
        x: control.horizontal ? control.leftPadding + control.visualPosition * (control.availableWidth - width) : (control.width - width) / 2
        y: control.horizontal ? (control.height - height) / 2 : control.topPadding + control.visualPosition * (control.availableHeight - height)
        width: 12; height: 12; radius: 2
        color: control.pressed ? "#c0caf5" : "#7aa2f7"
        border.color: "#7aa2f7"
    }
}
