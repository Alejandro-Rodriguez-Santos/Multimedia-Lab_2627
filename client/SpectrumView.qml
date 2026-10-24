import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: view
    property var levels: []
    property bool active: false
    color: "#0c121f"
    radius: 18
    border.color: "#26344b"
    implicitHeight: 240

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12
        RowLayout {
            Label { text: "FREQUENCY SPECTRUM"; color: "#7de6cb"; font.letterSpacing: 2; font.pixelSize: 12 }
            Item { Layout.fillWidth: true }
            Label { text: view.active ? "● LIVE FFT" : "SIN SEÑAL"; color: view.active ? "#7de6cb" : "#64748b"; font.pixelSize: 11 }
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
                    color: "#1d2a3e"
                    Label { text: (-index * 24) + " dB"; color: "#52627b"; font.pixelSize: 9 }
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
                                GradientStop { position: 0; color: "#a7f3d0" }
                                GradientStop { position: 0.45; color: "#2dd4bf" }
                                GradientStop { position: 1; color: "#3454d1" }
                            }
                        }
                        Rectangle {
                            width: parent.width; height: 2
                            y: parent.height * (1 - parent.level) - 5
                            color: "#c4b5fd"; opacity: parent.level > 0.02 ? 0.8 : 0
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
                    text: modelData; color: "#7e90aa"; font.pixelSize: 10
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
