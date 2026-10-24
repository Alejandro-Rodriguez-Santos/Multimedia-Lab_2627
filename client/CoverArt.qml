import QtQuick

Rectangle {
    id: art
    property string source: ""
    radius: 16
    clip: true
    gradient: Gradient {
        GradientStop { position: 0; color: "#34355e" }
        GradientStop { position: 1; color: "#123e41" }
    }
    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: parent.width * (0.22 + index * 0.16); height: width
            radius: width / 2; color: "transparent"
            border.width: index === 0 ? 3 : 1
            border.color: index === 0 ? "#76dfbf" : "#486c7b"
        }
    }
    Image {
        anchors.fill: parent
        source: art.source
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        visible: status === Image.Ready
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.color: "#577086"; radius: 16; opacity: 0.35 }
}
