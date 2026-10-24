import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: view
    property var levels: []
    property bool active: false
    color: "#181818"
    radius: 12
    border.color: "#292929"
    implicitHeight: 240

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12
        RowLayout {
            Label { text: "ESPECTRO DE FRECUENCIAS"; color: "#1ed760"; font.letterSpacing: 1; font.pixelSize: 11; font.bold: true }
            Item { Layout.fillWidth: true }
            Label { text: view.active ? "● EN DIRECTO" : "SIN SEÑAL"; color: view.active ? "#1ed760" : "#898989"; font.pixelSize: 11 }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    width: parent.width; height: 1
                    y: parent.height * index / 3
                    color: "#303030"
                    Label { text: (-index * 24) + " dB"; color: "#898989"; font.pixelSize: 9 }
                }
            }
            Row {
                anchors.fill: parent
                anchors.leftMargin: 36
                spacing: 3
                Repeater {
                    model: 64
                    Item {
                        required property int index
                        width: Math.max(1, (parent.width - 63 * 3) / 64)
                        height: parent.height
                        property real level: view.active && view.levels.length > index ? view.levels[index] : 0
                        Behavior on level { NumberAnimation { duration: 95 } }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, parent.height * parent.level)
                            radius: Math.min(3, width / 2)
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#8df5b0" }
                                GradientStop { position: 0.45; color: "#1ed760" }
                                GradientStop { position: 1; color: "#146c37" }
                            }
                        }
                        Rectangle {
                            width: parent.width; height: 2
                            y: parent.height * (1 - parent.level) - 5
                            color: "#b8ffc9"; opacity: parent.level > 0.02 ? 0.8 : 0
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.leftMargin: 36
            Repeater {
                model: ["20 Hz", "80", "320", "1.3k", "5k", "20k Hz"]
                Label {
                    required property string modelData
                    text: modelData; color: "#a7a7a7"; font.pixelSize: 10
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
