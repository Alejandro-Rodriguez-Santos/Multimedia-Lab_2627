import QtQuick

Rectangle {
    id: art
    property string source: ""
    radius: 8
    clip: true
    gradient: Gradient {
        GradientStop { position: 0; color: "#204f33" }
        GradientStop { position: 1; color: "#111e16" }
    }
    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: parent.width * (0.22 + index * 0.16); height: width
            radius: width / 2; color: "transparent"
            border.width: index === 0 ? 3 : 1
            border.color: index === 0 ? "#1ed760" : "#3b7050"
        }
    }
    Image {
        anchors.fill: parent
        source: art.source
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        visible: status === Image.Ready
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.color: "#6b8d76"; radius: 8; opacity: 0.25 }
}
