import QtQuick
import QtQuick.Controls

Rectangle {
    id: waveform
    property var samples: []
    property real progress: 0
    signal seekRequested(real fraction)
    color: "#13141c"
    radius: 2
    border.color: "#414868"
    implicitHeight: 96
    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: 14
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "#414868";
            ctx.fillRect(0, height / 2, width, 1);
            const n = waveform.samples.length;
            for (let i = 0; i < n; i++) {
                const bar = Math.max(1, Math.min(1, waveform.samples[i]) * height);
                ctx.fillStyle = i / n <= waveform.progress ? "#7aa2f7" : "#565f89";
                ctx.fillRect(i * width / n, (height - bar) / 2, Math.max(1, width / n - 1), bar);
            }
            if (n) {
                ctx.fillStyle = "#c0caf5";
                ctx.fillRect(width * waveform.progress, 0, 1, height);
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: waveform.samples.length > 0
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => waveform.seekRequested(Math.max(0, Math.min(1, mouse.x / width)))
        }
    }
    onSamplesChanged: canvas.requestPaint()
    onProgressChanged: canvas.requestPaint()
}
