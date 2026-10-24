import QtQuick

Rectangle {
    id: art
    property string source: ""
    radius: 2
    clip: true
    gradient: Gradient {
        GradientStop { position: 0; color: "#24283b" }
        GradientStop { position: 1; color: "#13141c" }
    }
    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: parent.width * (0.22 + index * 0.16); height: width
            radius: width / 2; color: "transparent"
            border.width: index === 0 ? 3 : 1
            border.color: index === 0 ? "#7aa2f7" : "#414868"
        }
    }
    Image {
        anchors.fill: parent
        source: art.source
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        visible: status === Image.Ready
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.color: "#414868"; radius: 2; opacity: 0.8 }
}
