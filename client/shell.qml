import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root
    property bool ready: false
    property var tracks: []
    property string title: "Tu música, a tu manera"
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
    property bool hasAnalysisFrame: false
    property bool liveAnalysis: analysisAvailable && hasAnalysisFrame && !idle && !paused && !buffering
    property string analysisStatus: "Preparando análisis…"
    property string liveStatus: !analysisAvailable ? analysisStatus : idle ? "Selecciona una canción para medir el audio." : paused ? "En pausa · sin medición en directo." : buffering ? "Esperando audio del búfer…" : "Esperando muestras de audio…"
    property var eqGains: [0, 0, 0, 0, 0, 0]
    property real headroom: 0
    property real volume: 70
    property int page: 0
    property bool analysisExpanded: false
    property string searchQuery: ""
    property int currentIndex: tracks.findIndex(track => track.url === currentUrl)
    property var visibleTracks: tracks.map((track, index) => ({title: track.title, url: track.url, trackIndex: index}))
                                     .filter(track => track.title.toLowerCase().includes(searchQuery.trim().toLowerCase()))
    property string status: !ready ? "INICIANDO" : buffering ? "CARGANDO BÚFER" : idle ? "PREPARADO" : paused ? "EN PAUSA" : "REPRODUCIENDO"

    function send(message) { if (ready) engine.write(JSON.stringify(message) + "\n"); }
    function playAdjacent(step) {
        const index = currentIndex + step;
        if (index >= 0 && index < tracks.length) send({action: "play", index: index});
    }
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
                hasAnalysisFrame = false;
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
                if (analysisAvailable && !idle && !paused && !buffering) {
                    hasAnalysisFrame = true;
                    analysisTimeout.restart();
                }
            } else if (event.event === "analysis_status") {
                analysisAvailable = event.available; analysisStatus = event.message;
                if (!event.available) hasAnalysisFrame = false;
            } else if (event.event === "equalizer") headroom = event.headroom;
            else if (event.event === "error") errorText = event.message;
            else if (event.event === "property") {
                switch (event.name) {
                case "time-pos": position = event.value || 0; break;
                case "duration": duration = event.value || 0; break;
                case "pause": paused = !!event.value; if (paused) hasAnalysisFrame = false; break;
                case "paused-for-cache": buffering = !!event.value; if (buffering) hasAnalysisFrame = false; break;
                case "idle-active": idle = !!event.value; if (idle) hasAnalysisFrame = false; break;
                case "demuxer-cache-duration": cacheSeconds = event.value || 0; break;
                case "volume": volume = event.value === null ? 70 : event.value; break;
                }
            }
        } catch (error) { errorText = "Respuesta del motor no válida: " + error; }
    }

    Timer {
        id: analysisTimeout
        interval: 1500
        onTriggered: root.hasAnalysisFrame = false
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
        title: "Karaoke LAN · Tu música"
        visible: true
        implicitWidth: 1220
        implicitHeight: 900
        color: "#000000"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 54
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                spacing: 12
                Rectangle {
                    width: 32; height: 32; radius: 16; color: "#1ed760"
                    Text { anchors.centerIn: parent; text: "♫"; font.bold: true; font.pixelSize: 21; color: "#07150d" }
                }
                ColumnLayout {
                    spacing: 0
                    Label { text: "Karaoke LAN"; color: "#ffffff"; font.pixelSize: 17; font.bold: true }
                    Label { text: "Tu música en tu red"; color: "#a7a7a7"; font.pixelSize: 10 }
                }
                Item { Layout.fillWidth: true }
                TextField {
                    id: searchInput
                    Layout.preferredWidth: 340
                    placeholderText: "Buscar en tu biblioteca"
                    color: "#ffffff"; font.pixelSize: 12
                    selectByMouse: true
                    onTextChanged: root.searchQuery = text
                    background: Rectangle { radius: height / 2; color: "#242424"; border.color: searchInput.activeFocus ? "#ffffff" : "transparent" }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: 170; implicitHeight: 28
                    radius: 14; color: "#181818"
                    Label { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; text: "●  " + root.status; color: "#1ed760"; font.pixelSize: 10; font.bold: true; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                }
            }
            Label { visible: root.errorText !== ""; text: root.errorText; color: "#ffb3ac"; wrapMode: Text.Wrap; Layout.fillWidth: true; Layout.leftMargin: 18 }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 278
                    Layout.minimumWidth: 278
                    Layout.maximumWidth: 278
                    Layout.fillHeight: true
                    radius: 8; color: "#121212"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 12
                        Label { text: "⌂  Inicio"; color: root.page === 0 ? "#ffffff" : "#b3b3b3"; font.pixelSize: 16; font.bold: true
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.page = 0 }
                        }
                        Label { text: "⌕  Buscar"; color: "#b3b3b3"; font.pixelSize: 16; font.bold: true
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.page = 0; searchInput.forceActiveFocus(); } }
                        }
                        Rectangle { height: 1; color: "#303030"; Layout.fillWidth: true; Layout.topMargin: 4 }
                        Label { text: "▤  Tu biblioteca"; color: "#ffffff"; font.pixelSize: 19; font.bold: true }
                        Label { text: root.tracks.length + " CANCIONES · SERVIDOR LAN"; color: "#a7a7a7"; font.pixelSize: 10; font.bold: true }
                        Label { text: "CONECTAR CON"; color: "#a7a7a7"; font.pixelSize: 10; font.bold: true; Layout.topMargin: 6 }
                        TextField {
                            id: server
                            Layout.fillWidth: true
                            text: "http://127.0.0.1:8080"
                            color: "#ffffff"; font.pixelSize: 12
                            selectByMouse: true
                            background: Rectangle { radius: 5; color: "#242424"; border.color: server.activeFocus ? "#1ed760" : "#3b3b3b" }
                            onAccepted: root.send({action: "connect", server: text})
                        }
                        StudioButton { text: "Conectar servidor"; accent: true; enabled: root.ready; Layout.fillWidth: true; onClicked: root.send({action: "connect", server: server.text}) }
                        Rectangle { height: 1; color: "#303030"; Layout.fillWidth: true; Layout.topMargin: 6 }
                        Label { text: root.searchQuery ? "RESULTADOS · " + root.visibleTracks.length : "CANCIONES"; color: "#a7a7a7"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1 }
                        ListView {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            clip: true; spacing: 4; model: root.visibleTracks
                            ScrollBar.vertical: ScrollBar {}
                            delegate: Rectangle {
                                id: trackRow
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: 56; radius: 5
                                color: root.currentUrl === modelData.url ? "#282828" : (trackMouse.containsMouse ? "#222222" : "transparent")
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 8; spacing: 12
                                    Rectangle {
                                        Layout.preferredWidth: 38; Layout.preferredHeight: 38
                                        radius: 4; color: "#20442c"
                                        Label { anchors.centerIn: parent; text: "♫"; color: "#1ed760"; font.pixelSize: 20 }
                                    }
                                    Label {
                                        text: trackRow.modelData.title; color: root.currentUrl === trackRow.modelData.url ? "#1ed760" : "#ffffff"; font.pixelSize: 12
                                        Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                    }
                                }
                                MouseArea { id: trackMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.send({action: "play", index: trackRow.modelData.trackIndex}) }
                            }
                            Label {
                                visible: !root.visibleTracks.length
                                width: parent.width; anchors.centerIn: parent; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                                text: root.tracks.length ? "No hay canciones que coincidan." : "Conecta con tu servidor\ny elige algo para escuchar."; color: "#a7a7a7"; font.pixelSize: 12
                            }
                        }
                        Label { text: "HTTP STREAMING  ·  " + root.cacheSeconds.toFixed(1) + " s de búfer"; color: "#a7a7a7"; font.pixelSize: 10 }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumWidth: 0; spacing: 0
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        radius: 8; color: "#181818"; clip: true
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 22; spacing: 16
                            Label { text: "TU ESPACIO DE MÚSICA"; color: "#b3b3b3"; font.pixelSize: 11; font.bold: true; font.letterSpacing: 2 }
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: 206
                        radius: 8
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#27623d" }
                            GradientStop { position: 1; color: "#202820" }
                        }
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 20; spacing: 24
                            CoverArt { Layout.preferredWidth: 164; Layout.preferredHeight: 164; source: root.cover }
                            ColumnLayout {
                                Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 9
                                Label { text: root.coverKind ? "AHORA SUENA  ·  " + root.coverKind.toUpperCase() : "AHORA SUENA"; color: "#d1f7dc"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1 }
                                Label { text: root.title; color: "#ffffff"; font.pixelSize: 32; font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                Label { text: (root.info.artist || "Selecciona una canción") + "  ·  " + (root.info.album || "Streaming desde tu red local"); color: "#e0e9e1"; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
                                Label { text: root.info.codec ? root.info.codec + "   ·   " + (root.info.sampleRate / 1000) + " kHz   ·   " + root.info.channels + " canales" : "ESCUCHA · EXPLORA · AJUSTA"; color: "#c4d9c9"; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Repeater {
                            model: ["Inicio", "Análisis del audio", "Ecualizador"]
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
                            spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: root.searchQuery ? "Resultados" : "Tu biblioteca"; color: "#ffffff"; font.pixelSize: 20; font.bold: true }
                                Item { Layout.fillWidth: true }
                                Label { text: root.visibleTracks.length + " canciones"; color: "#b3b3b3"; font.pixelSize: 12 }
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#333333" }
                            ListView {
                                id: mainTracks
                                Layout.fillWidth: true; Layout.fillHeight: true
                                clip: true; spacing: 2; model: root.visibleTracks
                                ScrollBar.vertical: ScrollBar {}
                                delegate: Rectangle {
                                    id: songRow
                                    required property var modelData
                                    required property int index
                                    width: mainTracks.width; height: 54; radius: 4
                                    color: songMouse.containsMouse ? "#303030" : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 16; spacing: 18
                                        Label {
                                            Layout.preferredWidth: 22
                                            text: root.currentUrl === songRow.modelData.url ? "♫" : String(songRow.modelData.trackIndex + 1)
                                            color: root.currentUrl === songRow.modelData.url ? "#1ed760" : "#b3b3b3"; font.pixelSize: 13
                                        }
                                        Rectangle {
                                            Layout.preferredWidth: 40; Layout.preferredHeight: 40
                                            radius: 4; color: "#20442c"
                                            Label { anchors.centerIn: parent; text: "♫"; color: "#1ed760"; font.pixelSize: 20 }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 2
                                            Label { text: songRow.modelData.title; color: root.currentUrl === songRow.modelData.url ? "#1ed760" : "#ffffff"; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
                                            Label { text: root.currentUrl === songRow.modelData.url ? (root.info.artist || "Reproduciendo") : "Tu biblioteca LAN"; color: "#b3b3b3"; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                                        }
                                        Label { text: root.currentUrl === songRow.modelData.url && root.duration ? root.clock(root.duration) : ""; color: "#b3b3b3"; font.pixelSize: 12 }
                                    }
                                    MouseArea { id: songMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.send({action: "play", index: songRow.modelData.trackIndex}) }
                                }
                                Label {
                                    visible: !root.visibleTracks.length
                                    anchors.centerIn: parent
                                    text: root.tracks.length ? "No se encontraron canciones." : "Conecta tu servidor para ver las canciones aquí."
                                    color: "#b3b3b3"; font.pixelSize: 13
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; implicitHeight: 40
                                radius: 6; color: analysisMouse.containsMouse ? "#303030" : "#242424"
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                    Label { text: "Análisis en directo"; color: "#ffffff"; font.pixelSize: 13; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Label { text: root.analysisExpanded ? "Ocultar  ▴" : "Mostrar  ▾"; color: "#1ed760"; font.pixelSize: 12 }
                                }
                                MouseArea { id: analysisMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.analysisExpanded = !root.analysisExpanded }
                            }
                            ColumnLayout {
                                visible: root.analysisExpanded
                                Layout.fillWidth: true; spacing: 8
                                SpectrumView {
                                    Layout.fillWidth: true; Layout.preferredHeight: 170
                                    levels: root.spectrum; active: root.liveAnalysis
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label { text: "FORMA DE ONDA"; color: "#b3b3b3"; font.pixelSize: 10; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Label {
                                        text: root.summary.waveform ? "Pulsa para saltar" : root.scanError || (root.currentUrl ? "Analizando… " + (root.scanProgress >= 0 ? Math.round(root.scanProgress * 100) + "%" : "") : "Selecciona una canción")
                                        color: root.scanError ? "#ffb3ac" : "#b3b3b3"; font.pixelSize: 10; elide: Text.ElideRight
                                    }
                                }
                                WaveformView {
                                    Layout.fillWidth: true; Layout.preferredHeight: 70
                                    samples: root.summary.waveform || []
                                    progress: root.duration ? root.position / root.duration : 0
                                    onSeekRequested: fraction => root.send({action: "seek", seconds: fraction * root.duration})
                                }
                                Label {
                                    text: root.liveAnalysis ? "RMS  " + root.rms.toFixed(1) + " dBFS   ·   Pico  " + root.peak.toFixed(1) + " dBFS   ·   " + root.dominant + " Hz" : root.liveStatus
                                    color: root.analysisAvailable ? "#b3b3b3" : "#ffb3ac"; font.pixelSize: 10
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                }
                            }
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
                                    radius: 8; color: "#242424"
                                    ColumnLayout {
                                        id: staticColumn
                                        anchors.fill: parent; anchors.margins: 18; spacing: 14
                                        Label { text: "01  /  FICHA DE LA CANCIÓN"; color: "#1ed760"; font.pixelSize: 12; font.letterSpacing: 1 }
                                        Label { text: "Análisis fijo del archivo completo · antes del EQ y del volumen"; color: "#b3b3b3"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                        Label {
                                            text: root.info.codec ? "Duración  " + root.clock(root.info.duration) + "     •     " + root.info.codec + "     •     " + root.info.sampleRate + " Hz     •     " + root.info.channels + " canales\nBitrate de audio  " + (root.info.bitrate ? root.info.bitrate + " kbit/s" : "No disponible") + "     •     Archivo  " + (root.info.size ? root.info.size + " MB" : "Tamaño desconocido") : "Selecciona una canción para ver sus datos."
                                            color: "#f3f3f3"; font.pixelSize: 12; lineHeight: 1.6; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        WaveformView {
                                            Layout.fillWidth: true
                                            samples: root.summary.waveform || []
                                            progress: root.duration ? root.position / root.duration : 0
                                            onSeekRequested: fraction => root.send({action: "seek", seconds: fraction * root.duration})
                                        }
                                        Label {
                                            text: root.summary.waveform ? "RMS global   " + root.summary.rms + " dBFS     •     Pico   " + root.summary.peak + " dBFS     •     Factor de cresta   " + root.summary.crest + " dB" : root.scanError || (root.currentUrl ? "Analizando el archivo completo… " + (root.scanProgress >= 0 ? Math.round(root.scanProgress * 100) + "%" : "") : "Sin archivo seleccionado")
                                            color: root.scanError ? "#ffb3ac" : "#1ed760"; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        ProgressBar { visible: root.currentUrl !== "" && !root.summary.waveform && !root.scanError; Layout.fillWidth: true; value: root.scanProgress; indeterminate: root.scanProgress < 0 }
                                        Label { text: "La forma de onda no cambia con el EQ. El factor de cresta es la distancia entre el pico y el nivel RMS; no es una medición LUFS."; color: "#a7a7a7"; font.pixelSize: 10; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                    }
                                }
                                Label { text: "02  /  EN DIRECTO"; color: "#1ed760"; font.pixelSize: 12; font.letterSpacing: 1 }
                                SpectrumView { Layout.fillWidth: true; Layout.preferredHeight: 230; levels: root.spectrum; active: root.liveAnalysis }
                                RowLayout {
                                    spacing: 10
                                    Repeater {
                                        model: ["GRAVES", "MEDIOS", "AGUDOS"]
                                        Rectangle {
                                            required property int index
                                            required property string modelData
                                            Layout.fillWidth: true; implicitHeight: 106
                                            radius: 8; color: "#242424"
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 14; spacing: 6
                                                Label { text: modelData; color: "#b3b3b3"; font.pixelSize: 10; font.letterSpacing: 1 }
                                                Label { text: root.liveAnalysis ? root.bands[index].toFixed(1) + "%" : "—"; color: "#1ed760"; font.pixelSize: 26; font.bold: true }
                                                Label { text: ["20–250 Hz", "250 Hz–4 kHz", "4–20 kHz"][index]; color: "#a7a7a7"; font.pixelSize: 10 }
                                            }
                                        }
                                    }
                                }
                                Label { text: root.liveAnalysis ? "RMS  " + root.rms.toFixed(1) + " dBFS     •     Pico  " + root.peak.toFixed(1) + " dBFS     •     Dominante  " + root.dominant + " Hz" : root.liveStatus; color: "#f3f3f3"; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Label { text: "Energía relativa por bandas, después del EQ y el volumen. La frecuencia dominante no equivale a la nota musical."; color: "#a7a7a7"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                        Rectangle {
                            radius: 8; color: "#242424"
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 22; spacing: 14
                                Label { text: "Encuentra tu sonido."; color: "#ffffff"; font.pixelSize: 24; font.bold: true }
                                Label { text: "SEIS BANDAS  /  ±12 dB"; color: "#b3b3b3"; font.pixelSize: 10; font.letterSpacing: 1 }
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
                                            Label { text: (root.eqGains[eqBand.index] > 0 ? "+" : "") + root.eqGains[eqBand.index] + " dB"; color: "#1ed760"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 12 }
                                            StudioSlider {
                                                orientation: Qt.Vertical; Layout.fillHeight: true; Layout.alignment: Qt.AlignHCenter
                                                from: -12; to: 12; stepSize: 1; enabled: root.ready
                                                value: root.eqGains[eqBand.index]
                                                onMoved: { const gains = root.eqGains.slice(); gains[eqBand.index] = value; root.setEq(gains); }
                                            }
                                            Label { text: eqBand.modelData; color: "#b3b3b3"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 11 }
                                        }
                                    }
                                }
                                Label { text: "Margen automático: −" + root.headroom + " dB. Compensa los realces para reducir el riesgo de saturación."; color: "#b3b3b3"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                    }
                            Label { text: root.analysisStatus; color: root.analysisAvailable ? "#a7a7a7" : "#ffb3ac"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 86
                color: "#181818"; radius: 6
                RowLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 16
                    CoverArt { Layout.preferredWidth: 52; Layout.preferredHeight: 52; source: root.cover }
                    ColumnLayout {
                        Layout.preferredWidth: 176; spacing: 2
                        Label { text: root.title; color: "#ffffff"; font.pixelSize: 12; font.bold: true; Layout.fillWidth: true; elide: Text.ElideRight }
                        Label { text: root.info.artist || "Tu biblioteca"; color: "#b3b3b3"; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        Layout.preferredWidth: 510; Layout.maximumWidth: 570; spacing: 3
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter; spacing: 12
                            StudioButton {
                                text: "⏮"; enabled: root.ready && root.currentIndex > 0
                                onClicked: root.playAdjacent(-1)
                            }
                            StudioButton {
                                text: root.paused ? "▶" : "Ⅱ"
                                accent: true; enabled: root.ready && !root.idle
                                onClicked: root.send({action: "pause"})
                            }
                            StudioButton {
                                text: "⏭"; enabled: root.ready && root.currentIndex >= 0 && root.currentIndex < root.tracks.length - 1
                                onClicked: root.playAdjacent(1)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Label { text: root.clock(root.position); color: "#b3b3b3"; font.pixelSize: 11 }
                            StudioSlider {
                                id: seek
                                Layout.fillWidth: true
                                from: 0; to: Math.max(root.duration, 1); enabled: !root.idle && root.duration > 0
                                Binding { target: seek; property: "value"; value: root.position; when: !seek.pressed }
                                onMoved: root.send({action: "seek", seconds: value})
                            }
                            Label { text: root.clock(root.duration); color: "#b3b3b3"; font.pixelSize: 11 }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Label { text: "VOL"; color: "#b3b3b3"; font.pixelSize: 10 }
                    StudioSlider {
                        id: volumeSlider
                        Layout.preferredWidth: 104; from: 0; to: 100
                        Binding { target: volumeSlider; property: "value"; value: root.volume; when: !volumeSlider.pressed }
                        onMoved: root.send({action: "volume", value: value})
                    }
                }
            }
        }
    }
}
