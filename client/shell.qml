import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root
    property bool ready: false
    property var tracks: []
    property string title: "Tu música, al detalle."
    property string currentUrl: ""
    property string cover: ""
    property string coverKind: ""
    property var info: ({})
    property var summary: ({})
    property real scanProgress: 0
    property string scanError: ""
    property string errorText: ""
    property bool paused: false
    property bool buffering: false
    property bool idle: true
    property real position: 0
    property real duration: 0
    property real cacheSeconds: 0
    property var spectrum: []
    property var bands: [0, 0, 0]
    property real rms: -96
    property real peak: -96
    property real dominant: 0
    property bool analysisAvailable: false
    property string analysisStatus: "Preparando análisis…"
    property var eqGains: [0, 0, 0, 0, 0, 0]
    property real headroom: 0
    property int page: 0
    property string status: !ready ? "INICIANDO" : buffering ? "CARGANDO BÚFER" : idle ? "PREPARADO" : paused ? "EN PAUSA" : "REPRODUCIENDO"

    function send(message) { if (ready) engine.write(JSON.stringify(message) + "\n"); }
    function setEq(gains) { eqGains = gains; send({action: "equalizer", gains: gains}); }
    function clock(seconds) {
        const n = Math.max(0, Math.floor(seconds || 0));
        return Math.floor(n / 60) + ":" + String(n % 60).padStart(2, "0");
    }
    function receive(line) {
        try {
            const event = JSON.parse(line);
            if (event.event === "ready") ready = true;
            else if (event.event === "catalog") {
                tracks = event.tracks;
                errorText = tracks.length ? "" : "Añade canciones a la carpeta media del servidor.";
            } else if (event.event === "track") {
                title = event.title; currentUrl = event.url;
                cover = ""; coverKind = ""; info = ({}); summary = ({});
                scanProgress = 0; scanError = ""; position = 0; duration = 0; errorText = "";
            } else if (["metadata", "cover", "static_progress", "static_analysis", "static_error"].includes(event.event)) {
                if (event.url !== currentUrl) return;
                if (event.event === "metadata") { info = event.data; if (info.title) title = info.title; }
                else if (event.event === "cover") { cover = event.source; coverKind = event.kind; }
                else if (event.event === "static_progress") scanProgress = event.progress;
                else if (event.event === "static_analysis") { summary = event.data; scanProgress = 1; }
                else scanError = event.message;
            } else if (event.event === "spectrum") {
                spectrum = event.bars; bands = event.bands; rms = event.rms; peak = event.peak; dominant = event.dominant;
            } else if (event.event === "analysis_status") {
                analysisAvailable = event.available; analysisStatus = event.message;
            } else if (event.event === "equalizer") headroom = event.headroom;
            else if (event.event === "error") errorText = event.message;
            else if (event.event === "property") {
                switch (event.name) {
                case "time-pos": position = event.value || 0; break;
                case "duration": duration = event.value || 0; break;
                case "pause": paused = !!event.value; break;
                case "paused-for-cache": buffering = !!event.value; break;
                case "idle-active": idle = !!event.value; break;
                case "demuxer-cache-duration": cacheSeconds = event.value || 0; break;
                }
            }
        } catch (error) { errorText = "Respuesta del motor no válida: " + error; }
    }

    Process {
        id: engine
        command: ["python3", decodeURIComponent(Qt.resolvedUrl("engine.py").toString().replace(/^file:\/\//, ""))]
        running: true
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.receive(data) }
        onExited: (exitCode, exitStatus) => {
            root.ready = false;
            root.errorText = "El motor se ha detenido. Reinicia el cliente y revisa la terminal.";
        }
    }

    FloatingWindow {
        title: "Karaoke LAN · Audio Studio"
        visible: true
        implicitWidth: 1220
        implicitHeight: 900
        color: "#0b101b"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 18
            RowLayout {
                spacing: 12
                Rectangle {
                    width: 38; height: 38; radius: 12; color: "#76dfbf"
                    Text { anchors.centerIn: parent; text: "K"; font.bold: true; font.pixelSize: 24; color: "#10221f" }
                }
                ColumnLayout {
                    spacing: 2
                    Label { text: "KARAOKE  /  STUDIO"; color: "#edf3fc"; font.pixelSize: 17; font.bold: true; font.letterSpacing: 2 }
                    Label { text: "TU BIBLIOTECA. OTRA FORMA DE ESCUCHAR."; color: "#71839e"; font.pixelSize: 9; font.letterSpacing: 1 }
                }
                Item { Layout.fillWidth: true }
                Label { text: "●  " + root.status; color: "#76dfbf"; font.pixelSize: 10; font.letterSpacing: 1 }
            }
            Label { visible: root.errorText !== ""; text: root.errorText; color: "#ffb3ac"; wrapMode: Text.Wrap; Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 20

                Rectangle {
                    Layout.preferredWidth: 250
                    Layout.fillHeight: true
                    radius: 18; color: "#121a29"; border.color: "#202c40"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 14
                        Label { text: "Biblioteca"; color: "#edf3fc"; font.pixelSize: 20; font.bold: true }
                        Label { text: root.tracks.length + " ARCHIVOS · SERVIDOR LAN"; color: "#71839e"; font.pixelSize: 10 }
                        TextField {
                            id: server
                            Layout.fillWidth: true
                            text: "http://127.0.0.1:8080"
                            color: "#dfe6f3"; font.pixelSize: 12
                            selectByMouse: true
                            background: Rectangle { radius: 8; color: "#0b1220"; border.color: server.activeFocus ? "#76dfbf" : "#2b3650" }
                            onAccepted: root.send({action: "connect", server: text})
                        }
                        StudioButton { text: "Conectar servidor"; accent: true; enabled: root.ready; Layout.fillWidth: true; onClicked: root.send({action: "connect", server: server.text}) }
                        Rectangle { height: 1; color: "#263146"; Layout.fillWidth: true }
                        ListView {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            clip: true; spacing: 6; model: root.tracks
                            ScrollBar.vertical: ScrollBar {}
                            delegate: Rectangle {
                                id: trackRow
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: 76; radius: 10
                                color: root.currentUrl === modelData.url ? "#253b40" : (trackMouse.containsMouse ? "#1d2940" : "transparent")
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 10
                                    Label { text: String(trackRow.index + 1).padStart(2, "0"); color: "#76dfbf"; font.pixelSize: 11 }
                                    Label {
                                        text: trackRow.modelData.title; color: "#dfe6f3"; font.pixelSize: 12
                                        Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                                    }
                                }
                                MouseArea { id: trackMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.send({action: "play", index: trackRow.index}) }
                            }
                            Label {
                                visible: !root.tracks.length
                                width: parent.width; anchors.centerIn: parent; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                                text: "Conecta con tu servidor\ny elige algo para escuchar."; color: "#71839e"; font.pixelSize: 12
                            }
                        }
                        Label { text: "HTTP STREAMING  /  " + root.cacheSeconds.toFixed(1) + " s de búfer"; color: "#71839e"; font.pixelSize: 9 }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true; spacing: 18
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: 192
                        radius: 18
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#20313e" }
                            GradientStop { position: 1; color: "#1b2038" }
                        }
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 18; spacing: 22
                            CoverArt { Layout.preferredWidth: 156; Layout.preferredHeight: 156; source: root.cover }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 8
                                Label { text: root.coverKind ? root.coverKind.toUpperCase() + "  /  AHORA SUENA" : "AHORA SUENA"; color: "#76dfbf"; font.pixelSize: 10; font.letterSpacing: 2 }
                                Label { text: root.title; color: "#f2f5ff"; font.pixelSize: 25; font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                Label { text: (root.info.artist || "Selecciona una canción") + "  ·  " + (root.info.album || "Streaming desde tu red local"); color: "#a4b4cb"; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                Label { text: root.info.codec ? root.info.codec + "   /   " + (root.info.sampleRate / 1000) + " kHz   /   " + root.info.channels + " canales" : "ESCUCHA · EXPLORA · AJUSTA"; color: "#8da4bd"; font.pixelSize: 11 }
                            }
                        }
                    }
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: ["Reproductor", "Análisis del audio", "Ecualizador"]
                            StudioButton {
                                required property int index
                                required property string modelData
                                text: modelData; accent: root.page === index
                                onClicked: root.page = index
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    StackLayout {
                        currentIndex: root.page
                        Layout.fillWidth: true; Layout.fillHeight: true
                        ColumnLayout {
                            spacing: 12
                            SpectrumView { Layout.fillWidth: true; Layout.fillHeight: true; levels: root.spectrum; active: root.analysisAvailable && !root.idle && !root.paused }
                            Label { text: "LA CANCIÓN, DE UN VISTAZO"; color: "#8da4bd"; font.pixelSize: 10; font.letterSpacing: 2 }
                            WaveformView {
                                Layout.fillWidth: true
                                samples: root.summary.waveform || []
                                progress: root.duration ? root.position / root.duration : 0
                                onSeekRequested: fraction => root.send({action: "seek", seconds: fraction * root.duration})
                            }
                            Label { text: root.summary.waveform ? "Pulsa la forma de onda para saltar a un instante." : root.scanError || (root.currentUrl ? "Preparando la forma de onda completa…" : "La forma de onda aparecerá al elegir una canción."); color: "#71839e"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                        }
                        ScrollView {
                            id: analysisScroll
                            clip: true
                            contentWidth: availableWidth
                            ColumnLayout {
                                width: analysisScroll.availableWidth; spacing: 16
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: staticColumn.implicitHeight + 36
                                    radius: 16; color: "#151f30"; border.color: "#28354c"
                                    ColumnLayout {
                                        id: staticColumn
                                        anchors.fill: parent; anchors.margins: 18; spacing: 14
                                        Label { text: "01  /  FICHA DE LA CANCIÓN"; color: "#c4b5fd"; font.pixelSize: 12; font.letterSpacing: 2 }
                                        Label { text: "Análisis fijo del archivo completo · antes del EQ y del volumen"; color: "#9bacbf"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                        Label {
                                            text: root.info.codec ? "Duración  " + root.clock(root.info.duration) + "     •     " + root.info.codec + "     •     " + root.info.sampleRate + " Hz     •     " + root.info.channels + " canales\nBitrate de audio  " + (root.info.bitrate ? root.info.bitrate + " kbit/s" : "No disponible") + "     •     Archivo  " + (root.info.size ? root.info.size + " MB" : "Tamaño desconocido") : "Selecciona una canción para ver sus datos."
                                            color: "#dbe5f4"; font.pixelSize: 12; lineHeight: 1.6; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        WaveformView {
                                            Layout.fillWidth: true
                                            samples: root.summary.waveform || []
                                            progress: root.duration ? root.position / root.duration : 0
                                            onSeekRequested: fraction => root.send({action: "seek", seconds: fraction * root.duration})
                                        }
                                        Label {
                                            text: root.summary.waveform ? "RMS global   " + root.summary.rms + " dBFS     •     Pico   " + root.summary.peak + " dBFS     •     Factor de cresta   " + root.summary.crest + " dB" : root.scanError || (root.currentUrl ? "Analizando el archivo completo… " + (root.scanProgress >= 0 ? Math.round(root.scanProgress * 100) + "%" : "") : "Sin archivo seleccionado")
                                            color: root.scanError ? "#ffb3ac" : "#c4b5fd"; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        ProgressBar { visible: root.currentUrl !== "" && !root.summary.waveform && !root.scanError; Layout.fillWidth: true; value: root.scanProgress; indeterminate: root.scanProgress < 0 }
                                        Label { text: "La forma de onda no cambia con el EQ. El factor de cresta es la distancia entre el pico y el nivel RMS; no es una medición LUFS."; color: "#71839e"; font.pixelSize: 10; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                    }
                                }
                                Label { text: "02  /  EN DIRECTO"; color: "#76dfbf"; font.pixelSize: 12; font.letterSpacing: 2 }
                                SpectrumView { Layout.fillWidth: true; Layout.preferredHeight: 230; levels: root.spectrum; active: root.analysisAvailable && !root.idle && !root.paused }
                                RowLayout {
                                    spacing: 10
                                    Repeater {
                                        model: ["GRAVES", "MEDIOS", "AGUDOS"]
                                        Rectangle {
                                            required property int index
                                            required property string modelData
                                            Layout.fillWidth: true; implicitHeight: 106
                                            radius: 12; color: "#182337"
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 14; spacing: 6
                                                Label { text: modelData; color: "#8da4bd"; font.pixelSize: 10; font.letterSpacing: 1 }
                                                Label { text: root.analysisAvailable ? root.bands[index].toFixed(1) + "%" : "—"; color: ["#76dfbf", "#93c5fd", "#c4b5fd"][index]; font.pixelSize: 26; font.bold: true }
                                                Label { text: ["20–250 Hz", "250 Hz–4 kHz", "4–20 kHz"][index]; color: "#71839e"; font.pixelSize: 10 }
                                            }
                                        }
                                    }
                                }
                                Label { text: "RMS  " + root.rms.toFixed(1) + " dBFS     •     Pico  " + root.peak.toFixed(1) + " dBFS     •     Dominante  " + root.dominant + " Hz"; color: "#dbe5f4"; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Label { text: "Energía relativa por bandas, después del EQ y el volumen. La frecuencia dominante no equivale a la nota musical."; color: "#71839e"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                        Rectangle {
                            radius: 18; color: "#151f30"; border.color: "#28354c"
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 22; spacing: 14
                                Label { text: "Encuentra tu sonido."; color: "#edf3fc"; font.pixelSize: 24; font.bold: true }
                                Label { text: "SEIS BANDAS  /  ±12 dB"; color: "#8da4bd"; font.pixelSize: 10; font.letterSpacing: 2 }
                                RowLayout {
                                    Repeater {
                                        model: ["Plano", "Graves", "Voz", "Brillante"]
                                        StudioButton {
                                            required property int index
                                            required property string modelData
                                            text: modelData; enabled: root.ready
                                            onClicked: root.setEq([[0,0,0,0,0,0], [6,3,0,-1,0,0], [-3,-2,1,3,2,-1], [-2,0,0,1,3,5]][index])
                                        }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; Layout.fillHeight: true
                                    Repeater {
                                        model: ["60 Hz", "170 Hz", "350 Hz", "1 kHz", "3.5 kHz", "10 kHz"]
                                        ColumnLayout {
                                            id: eqBand
                                            required property int index
                                            required property string modelData
                                            Layout.fillWidth: true
                                            Label { text: (root.eqGains[eqBand.index] > 0 ? "+" : "") + root.eqGains[eqBand.index] + " dB"; color: "#76dfbf"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 12 }
                                            StudioSlider {
                                                orientation: Qt.Vertical; Layout.fillHeight: true; Layout.alignment: Qt.AlignHCenter
                                                from: -12; to: 12; stepSize: 1; enabled: root.ready
                                                value: root.eqGains[eqBand.index]
                                                onMoved: { const gains = root.eqGains.slice(); gains[eqBand.index] = value; root.setEq(gains); }
                                            }
                                            Label { text: eqBand.modelData; color: "#8da4bd"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 11 }
                                        }
                                    }
                                }
                                Label { text: "Margen automático: −" + root.headroom + " dB. Compensa los realces para reducir el riesgo de saturación."; color: "#71839e"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                    }
                    Label { text: root.analysisStatus; color: root.analysisAvailable ? "#61748e" : "#ffb3ac"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 86
                color: "#151e2e"; radius: 16; border.color: "#26334a"
                RowLayout {
                    anchors.fill: parent; anchors.margins: 16; spacing: 16
                    CoverArt { Layout.preferredWidth: 50; Layout.preferredHeight: 50; source: root.cover }
                    StudioButton { text: root.paused ? "▶  Continuar" : "Ⅱ  Pausar"; accent: true; enabled: root.ready && !root.idle; onClicked: root.send({action: "pause"}) }
                    Label { text: root.clock(root.position); color: "#b4c5da"; font.pixelSize: 11 }
                    StudioSlider {
                        id: seek
                        Layout.fillWidth: true
                        from: 0; to: Math.max(root.duration, 1); enabled: !root.idle && root.duration > 0
                        Binding { target: seek; property: "value"; value: root.position; when: !seek.pressed }
                        onMoved: root.send({action: "seek", seconds: value})
                    }
                    Label { text: root.clock(root.duration); color: "#71839e"; font.pixelSize: 11 }
                    Label { text: "VOL"; color: "#71839e"; font.pixelSize: 10 }
                    StudioSlider { Layout.preferredWidth: 100; from: 0; to: 100; value: 70; onMoved: root.send({action: "volume", value: value}) }
                }
            }
        }
    }
}
