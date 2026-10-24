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
        radius: 3; color: "#2b3650"
        Rectangle {
            width: control.horizontal ? parent.width * control.position : parent.width
            height: control.horizontal ? parent.height : parent.height * control.position
            y: control.horizontal ? 0 : parent.height - height
            radius: 3; color: "#76dfbf"
        }
    }
    handle: Rectangle {
        x: control.horizontal ? control.leftPadding + control.visualPosition * (control.availableWidth - width) : (control.width - width) / 2
        y: control.horizontal ? (control.height - height) / 2 : control.topPadding + control.visualPosition * (control.availableHeight - height)
        width: 14; height: 14; radius: 7
        color: control.pressed ? "#ffffff" : "#b3f4df"
        border.color: "#76dfbf"
    }
}
