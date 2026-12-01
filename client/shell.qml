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
    property real uiScale: 1.0
    property bool analysisExpanded: false
    property string searchQuery: ""
    property bool youtubeMode: false
    property var youtubeTracks: []
    property bool youtubeBusy: false
    property string youtubeStatus: "Busca música y pulsa Intro."
    property int currentIndex: tracks.findIndex(track => track.url === currentUrl)
    property var visibleTracks: youtubeMode ? youtubeTracks.map((track, index) => ({title: track.title, url: track.url, author: track.author, durationText: track.durationText, trackIndex: index})) : tracks.map((track, index) => ({title: track.title, url: track.url, trackIndex: index}))
                                     .filter(track => track.title.toLowerCase().includes(searchQuery.trim().toLowerCase()))
    property string status: !ready ? "INICIANDO" : buffering ? "CARGANDO BÚFER" : idle ? "PREPARADO" : paused ? "EN PAUSA" : "REPRODUCIENDO"

    function send(message) { if (ready) engine.write(JSON.stringify(message) + "\n"); }
    function showLan() {
        youtubeMode = false;
        page = 0;
        searchInput.text = "";
        send({action: "youtube_cancel"});
    }
    function connectServer() {
        if (!ready) return;
        showLan();
        errorText = "";
        send({action: "connect", server: server.text});
    }
    function playResult(index) { send({action: youtubeMode ? "youtube_play" : "play", index: index}); }
    function searchYoutube() { if (searchQuery.trim()) send({action: "youtube_search", query: searchQuery}); }
    function adjustScale(step) { uiScale = Math.max(0.8, Math.min(1.3, Math.round((uiScale + step) * 10) / 10)); }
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
            else if (event.event === "youtube_results") youtubeTracks = event.tracks;
            else if (event.event === "youtube_status") { youtubeBusy = event.busy; youtubeStatus = event.message; }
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
        title: "reproductor-lan :: audio"
        visible: true
        implicitWidth: 1220
        implicitHeight: 900
        color: "#0e0e14"

        Item {
            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                spacing: 12
                Rectangle {
                    width: 28; height: 28; radius: 2; color: "#7aa2f7"
                    Text { anchors.centerIn: parent; text: ">_"; font.family: "JetBrainsMono Nerd Font"; font.bold: true; font.pixelSize: 14; color: "#13141c" }
                }
                ColumnLayout {
                    spacing: 0
                    Label { text: "reproductor-lan"; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15; font.bold: true }
                    Label { text: "audio / lan / studio"; color: "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                }
                Item { Layout.fillWidth: true }
                TextField {
                    id: searchInput
                    Layout.preferredWidth: 220
                    Layout.minimumWidth: 110
                    placeholderText: root.youtubeMode ? "/ buscar en YouTube + Intro" : "/ buscar en biblioteca"
                    color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                    selectByMouse: true
                    onTextChanged: root.searchQuery = text
                    onAccepted: { if (root.youtubeMode) root.searchYoutube(); }
                    background: Rectangle { radius: 2; color: "#13141c"; border.color: searchInput.activeFocus ? "#7aa2f7" : "#414868" }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: 178; implicitHeight: 28
                    radius: 2; color: "#13141c"; border.color: "#414868"
                    Label { anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; text: "[" + root.status + "]"; color: "#9ece6a"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                }
                RowLayout {
                    spacing: 4
                    StudioButton { text: "A-"; enabled: root.uiScale > 0.8; onClicked: root.adjustScale(-0.1) }
                    Label {
                        text: Math.round(root.uiScale * 100) + "%"
                        color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                        Layout.preferredWidth: 42; horizontalAlignment: Text.AlignHCenter
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.uiScale = 1.0 }
                    }
                    StudioButton { text: "A+"; enabled: root.uiScale < 1.3; onClicked: root.adjustScale(0.1) }
                }
            }
            Label { visible: root.errorText !== ""; text: "[ERROR] " + root.errorText; color: "#f7768e"; font.family: "JetBrainsMono Nerd Font"; wrapMode: Text.Wrap; Layout.fillWidth: true; Layout.leftMargin: 10 }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 278
                    Layout.minimumWidth: 278
                    Layout.maximumWidth: 278
                    Layout.fillHeight: true
                    radius: 2; color: "#13141c"; border.color: "#414868"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 12
                        Label { text: root.page === 0 ? "> inicio" : "  inicio"; color: root.page === 0 ? "#7aa2f7" : "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.page = 0 }
                        }
                        Label { text: "/ buscar"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.page = 0; searchInput.forceActiveFocus(); } }
                        }
                        Rectangle { height: 1; color: "#414868"; Layout.fillWidth: true; Layout.topMargin: 4 }
                        Label { text: "[ biblioteca ]"; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15; font.bold: true }
                        Label { text: root.tracks.length + " archivos // servidor LAN"; color: "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                        Label { text: "HOST"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true; Layout.topMargin: 6 }
                        TextField {
                            id: server
                            Layout.fillWidth: true
                            text: "http://127.0.0.1:8080"
                            color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                            selectByMouse: true
                            background: Rectangle { radius: 2; color: "#1a1b26"; border.color: server.activeFocus ? "#7aa2f7" : "#414868" }
                            onAccepted: root.connectServer()
                        }
                        StudioButton { text: "[ conectar ]"; accent: true; enabled: root.ready; Layout.fillWidth: true; onClicked: root.connectServer() }
                        Rectangle { height: 1; color: "#414868"; Layout.fillWidth: true; Layout.topMargin: 6 }
                        Label { text: root.searchQuery ? "RESULTADOS  " + root.visibleTracks.length : "PISTAS"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                        ListView {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            clip: true; spacing: 4; model: root.visibleTracks
                            ScrollBar.vertical: ScrollBar {}
                            delegate: Rectangle {
                                id: trackRow
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: 50; radius: 2
                                color: root.currentUrl === modelData.url ? "#292e42" : (trackMouse.containsMouse ? "#24283b" : "transparent")
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 8; spacing: 12
                                    Rectangle {
                                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                                        radius: 2; color: "#1a1b26"; border.color: "#414868"
                                        Label { anchors.centerIn: parent; text: "♪"; color: "#7aa2f7"; font.pixelSize: 18 }
                                    }
                                    Label {
                                        text: trackRow.modelData.title; color: root.currentUrl === trackRow.modelData.url ? "#7aa2f7" : "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                        Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                    }
                                }
                                MouseArea { id: trackMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.playResult(trackRow.modelData.trackIndex) }
                            }
                            Label {
                                visible: !root.visibleTracks.length
                                width: parent.width; anchors.centerIn: parent; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                                text: root.youtubeMode ? "[ YouTube ]\nEscribe arriba y pulsa Intro." : root.tracks.length ? "[ sin coincidencias ]" : "[ sin conexión ]\nConecta tu servidor para comenzar."; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                            }
                        }
                        Label { text: "HTTP // BUFFER " + root.cacheSeconds.toFixed(1) + "s"; color: "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumWidth: 0; spacing: 0
                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        radius: 2; color: "#1a1b26"; border.color: "#414868"; clip: true
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 20; spacing: 12
                            Label { text: "~/reproductor-lan  >  " + ["inicio", "análisis", "ecualizador"][root.page]; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true }
                            RowLayout {
                                Layout.fillWidth: true
                                StudioButton { text: "LAN"; accent: !root.youtubeMode; onClicked: root.showLan() }
                                StudioButton { text: "YouTube"; accent: root.youtubeMode; onClicked: { root.youtubeMode = true; root.page = 0; searchInput.forceActiveFocus(); } }
                                StudioButton { visible: root.youtubeMode; text: root.youtubeBusy ? "Cancelar" : "Buscar"; enabled: root.ready; onClicked: root.youtubeBusy ? root.send({action: "youtube_cancel"}) : root.searchYoutube() }
                                Label { visible: root.youtubeMode; text: root.youtubeStatus; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                            }
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: 186
                        radius: 2; color: "#13141c"; border.color: "#414868"
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 14; spacing: 20
                            CoverArt { Layout.preferredWidth: 156; Layout.preferredHeight: 156; source: root.cover }
                            ColumnLayout {
                                Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 9
                                Label { text: root.coverKind ? "[ REPRODUCIENDO // " + root.coverKind.toUpperCase() + " ]" : "[ REPRODUCIENDO ]"; color: "#9ece6a"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                                Label { text: root.title; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 23; font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                                Label { text: (root.info.artist || "Selecciona una canción") + "  //  " + (root.info.album || "Streaming desde tu red local"); color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                Label { text: root.info.codec ? root.info.codec + "   //   " + (root.info.sampleRate / 1000) + " kHz   //   " + root.info.channels + " canales" : "ESCUCHA  //  EXPLORA  //  AJUSTA"; color: "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Repeater {
                            model: ["01  inicio", "02  análisis", "03  ecualizador"]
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
                        ScrollView {
                            id: homeScroll
                            clip: true
                            contentWidth: availableWidth
                            ColumnLayout {
                            width: homeScroll.availableWidth; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: root.searchQuery ? "[ resultados ]" : "[ pistas disponibles ]"; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17; font.bold: true }
                                Item { Layout.fillWidth: true }
                                Label { text: root.visibleTracks.length + " pistas"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#414868" }
                            ListView {
                                id: mainTracks
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.analysisExpanded ? 160 : Math.max(180, homeScroll.height - 100)
                                clip: true; spacing: 2; model: root.visibleTracks
                                ScrollBar.vertical: ScrollBar {}
                                delegate: Rectangle {
                                    id: songRow
                                    required property var modelData
                                    required property int index
                                    width: mainTracks.width; height: 52; radius: 2
                                    color: root.currentUrl === songRow.modelData.url ? "#292e42" : (songMouse.containsMouse ? "#24283b" : "transparent")
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 16; spacing: 18
                                        Label {
                                            Layout.preferredWidth: 22
                                            text: root.currentUrl === songRow.modelData.url ? "♫" : String(songRow.modelData.trackIndex + 1)
                                            color: root.currentUrl === songRow.modelData.url ? "#7aa2f7" : "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                        }
                                        Rectangle {
                                            Layout.preferredWidth: 40; Layout.preferredHeight: 40
                                            radius: 2; color: "#13141c"; border.color: "#414868"
                                            Label { anchors.centerIn: parent; text: "♪"; color: "#7aa2f7"; font.pixelSize: 20 }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 2
                                            Label { text: songRow.modelData.title; color: root.currentUrl === songRow.modelData.url ? "#7aa2f7" : "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                            Label { text: root.youtubeMode ? songRow.modelData.author : root.currentUrl === songRow.modelData.url ? (root.info.artist || "Reproduciendo") : "biblioteca LAN"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                                        }
                                        Label { text: root.youtubeMode ? songRow.modelData.durationText : root.currentUrl === songRow.modelData.url && root.duration ? root.clock(root.duration) : ""; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                                    }
                                    MouseArea { id: songMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.playResult(songRow.modelData.trackIndex) }
                                }
                                Label {
                                    visible: !root.visibleTracks.length
                                    anchors.centerIn: parent
                                    text: root.youtubeMode ? "[ busca música en YouTube con Intro ]" : root.tracks.length ? "[ sin coincidencias ]" : "[ conecta tu servidor para ver las pistas ]"
                                    color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true; implicitHeight: 40
                                radius: 2; color: analysisMouse.containsMouse ? "#292e42" : "#13141c"; border.color: "#414868"
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                    Label { text: "[ análisis en directo ]"; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Label { text: root.analysisExpanded ? "[ ocultar - ]" : "[ abrir + ]"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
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
                                    Label { text: "[ WAVEFORM ]"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                                    Item { Layout.fillWidth: true }
                                    Label {
                                        text: root.summary.waveform ? "Pulsa para saltar" : root.scanError || (root.currentUrl ? "Analizando… " + (root.scanProgress >= 0 ? Math.round(root.scanProgress * 100) + "%" : "") : "Selecciona una canción")
                                        color: root.scanError ? "#f7768e" : "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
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
                                    color: root.analysisAvailable ? "#a9b1d6" : "#f7768e"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                }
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
                                    radius: 2; color: "#13141c"; border.color: "#414868"
                                    ColumnLayout {
                                        id: staticColumn
                                        anchors.fill: parent; anchors.margins: 18; spacing: 14
                                        Label { text: "[ 01 / FICHA DE LA CANCIÓN ]"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                        Label { text: "Análisis fijo del archivo completo // antes del EQ y del volumen"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                        Label {
                                            text: root.info.codec ? "Duración  " + root.clock(root.info.duration) + "     •     " + root.info.codec + "     •     " + root.info.sampleRate + " Hz     •     " + root.info.channels + " canales\nBitrate de audio  " + (root.info.bitrate ? root.info.bitrate + " kbit/s" : "No disponible") + "     •     Archivo  " + (root.info.size ? root.info.size + " MB" : "Tamaño desconocido") : "Selecciona una canción para ver sus datos."
                                            color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; lineHeight: 1.6; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        WaveformView {
                                            Layout.fillWidth: true
                                            samples: root.summary.waveform || []
                                            progress: root.duration ? root.position / root.duration : 0
                                            onSeekRequested: fraction => root.send({action: "seek", seconds: fraction * root.duration})
                                        }
                                        Label {
                                            text: root.summary.waveform ? "RMS global   " + root.summary.rms + " dBFS     •     Pico   " + root.summary.peak + " dBFS     •     Factor de cresta   " + root.summary.crest + " dB" : root.scanError || (root.currentUrl ? "Analizando el archivo completo… " + (root.scanProgress >= 0 ? Math.round(root.scanProgress * 100) + "%" : "") : "Sin archivo seleccionado")
                                            color: root.scanError ? "#f7768e" : "#9ece6a"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap
                                        }
                                        ProgressBar { visible: root.currentUrl !== "" && !root.summary.waveform && !root.scanError; Layout.fillWidth: true; value: root.scanProgress; indeterminate: root.scanProgress < 0 }
                                        Label { text: "La forma de onda no cambia con el EQ. El factor de cresta es la distancia entre el pico y el nivel RMS; no es una medición LUFS."; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                    }
                                }
                                Label { text: "[ 02 / EN DIRECTO ]"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
                                SpectrumView { Layout.fillWidth: true; Layout.preferredHeight: 230; levels: root.spectrum; active: root.liveAnalysis }
                                RowLayout {
                                    spacing: 10
                                    Repeater {
                                        model: ["GRAVES", "MEDIOS", "AGUDOS"]
                                        Rectangle {
                                            required property int index
                                            required property string modelData
                                            Layout.fillWidth: true; implicitHeight: 106
                                            radius: 2; color: "#13141c"; border.color: "#414868"
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 14; spacing: 6
                                                Label { text: modelData; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                                Label { text: root.liveAnalysis ? root.bands[index].toFixed(1) + "%" : "—"; color: "#9ece6a"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 25; font.bold: true }
                                                Label { text: ["20–250 Hz", "250 Hz–4 kHz", "4–20 kHz"][index]; color: "#565f89"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                            }
                                        }
                                    }
                                }
                                Label { text: root.liveAnalysis ? "RMS  " + root.rms.toFixed(1) + " dBFS   //   Pico  " + root.peak.toFixed(1) + " dBFS   //   Dominante  " + root.dominant + " Hz" : root.liveStatus; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Label { text: "Energía relativa por bandas después del EQ y volumen; la frecuencia dominante no equivale a una nota musical."; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                        ScrollView {
                            id: eqScroll
                            clip: true
                            contentWidth: availableWidth
                            Rectangle {
                            width: eqScroll.availableWidth
                            implicitHeight: eqColumn.implicitHeight + 44
                            radius: 2; color: "#13141c"; border.color: "#414868"
                            ColumnLayout {
                                id: eqColumn
                                anchors.fill: parent; anchors.margins: 22; spacing: 14
                                Label { text: "[ ecualizador ]"; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 21; font.bold: true }
                                Label { text: "SEIS BANDAS  //  ±12 dB"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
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
                                    Layout.fillWidth: true; Layout.preferredHeight: 210
                                    Repeater {
                                        model: ["60 Hz", "170 Hz", "350 Hz", "1 kHz", "3.5 kHz", "10 kHz"]
                                        ColumnLayout {
                                            id: eqBand
                                            required property int index
                                            required property string modelData
                                            Layout.fillWidth: true
                                            Label { text: (root.eqGains[eqBand.index] > 0 ? "+" : "") + root.eqGains[eqBand.index] + " dB"; color: "#9ece6a"; font.family: "JetBrainsMono Nerd Font"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 12 }
                                            StudioSlider {
                                                orientation: Qt.Vertical; Layout.fillHeight: true; Layout.alignment: Qt.AlignHCenter
                                                from: -12; to: 12; stepSize: 1; enabled: root.ready
                                                value: root.eqGains[eqBand.index]
                                                onMoved: { const gains = root.eqGains.slice(); gains[eqBand.index] = value; root.setEq(gains); }
                                            }
                                            Label { text: eqBand.modelData; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; Layout.alignment: Qt.AlignHCenter; font.pixelSize: 11 }
                                        }
                                    }
                                }
                                Label { text: "Margen automático: −" + root.headroom + " dB. Compensa los realces para reducir el riesgo de saturación."; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                            }
                        }
                    }
                            Label { text: root.analysisStatus; color: root.analysisAvailable ? "#a9b1d6" : "#f7768e"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 86
                color: "#13141c"; radius: 2; border.color: "#414868"
                RowLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 16
                    CoverArt { Layout.preferredWidth: 52; Layout.preferredHeight: 52; source: root.cover }
                    ColumnLayout {
                        Layout.preferredWidth: 150; spacing: 2
                        Label { text: root.title; color: "#c0caf5"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true; Layout.fillWidth: true; elide: Text.ElideRight }
                        Label { text: root.info.artist || "Tu biblioteca"; color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        Layout.preferredWidth: 400; Layout.minimumWidth: 240; Layout.maximumWidth: 570; Layout.fillWidth: true; spacing: 3
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter; spacing: 12
                            StudioButton {
                                text: "[<<]"; enabled: root.ready && root.currentIndex > 0
                                onClicked: root.playAdjacent(-1)
                            }
                            StudioButton {
                                text: root.paused ? "[> play]" : "[|| pause]"
                                accent: true; enabled: root.ready && !root.idle
                                onClicked: root.send({action: "pause"})
                            }
                            StudioButton {
                                text: "[>>]"; enabled: root.ready && root.currentIndex >= 0 && root.currentIndex < root.tracks.length - 1
                                onClicked: root.playAdjacent(1)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Label { text: root.clock(root.position); color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                            StudioSlider {
                                id: seek
                                Layout.fillWidth: true
                                from: 0; to: Math.max(root.duration, 1); enabled: !root.idle && root.duration > 0
                                Binding { target: seek; property: "value"; value: root.position; when: !seek.pressed }
                                onMoved: root.send({action: "seek", seconds: value})
                            }
                            Label { text: root.clock(root.duration); color: "#a9b1d6"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11 }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Label { text: "VOL"; color: "#7aa2f7"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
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
}
