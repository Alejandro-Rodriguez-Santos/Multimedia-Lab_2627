#!/usr/bin/env python3
"""JSON-lines on stdin/stdout; mpv playback over its Unix IPC socket."""
import json
import os
from pathlib import Path
import socket
import signal
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import urljoin, urlsplit
from urllib.request import urlopen
from audio_analysis import AudioMonitor, equalizer_filter
from track_info import TrackInspector

OUTPUT_LOCK = threading.Lock()


def emit(event, **fields):
    with OUTPUT_LOCK:
        print(json.dumps({"event": event, **fields}), flush=True)


class Engine:
    def __init__(self, directory):
        self.tracks = []
        self.socket = socket.socket(socket.AF_UNIX)
        self.lock = threading.Lock()
        self.monitor = None
        self.directory = directory
        self.youtube_process = None
        self.youtube_lock = threading.RLock()
        self.youtube_generation = 0
        self.youtube_results = []
        self.inspector = TrackInspector(directory, emit)
        ipc = str(Path(directory) / "mpv.sock")
        command = ["mpv", "--no-config", "--idle=yes", "--no-video", "--no-terminal",
                   "--cache=yes", "--cache-secs=20", "--demuxer-max-bytes=16MiB",
                   "--volume=70", f"--input-ipc-server={ipc}"]
        if os.environ.get("MUSIC_LAN_NULL_AUDIO") == "1":
            command.append("--ao=null")
        else:
            try:
                self.monitor = AudioMonitor(emit)
                command.append(f"--audio-device=pulse/{self.monitor.name}")
                emit("analysis_status", available=True, message="Monitor aislado · FFT estéreo · después del EQ y volumen")
            except Exception as error:
                emit("analysis_status", available=False, message=f"Análisis no disponible (necesita pactl/parec): {error}")
        try:
            self.player = subprocess.Popen(command, stdout=sys.stderr, stderr=sys.stderr)
        except Exception:
            if self.monitor:
                self.monitor.close()
            raise
        try:
            deadline = time.monotonic() + 5
            while True:
                try:
                    self.socket.connect(ipc)
                    break
                except (FileNotFoundError, ConnectionRefusedError):
                    if self.player.poll() is not None or time.monotonic() > deadline:
                        raise RuntimeError("No se pudo iniciar mpv")
                    time.sleep(0.05)
        except Exception:
            self.close()
            raise
        threading.Thread(target=self.listen, daemon=True).start()
        for index, name in enumerate(["time-pos", "duration", "pause", "paused-for-cache",
                                      "demuxer-cache-duration", "idle-active", "volume"]):
            self.send(["observe_property", index, name])
        emit("ready")

    def send(self, command):
        with self.lock:
            self.socket.sendall((json.dumps({"command": command}) + "\n").encode())

    def listen(self):
        try:
            with self.socket.makefile("r") as source:
                for line in source:
                    message = json.loads(line)
                    if message.get("event") == "property-change":
                        emit("property", name=message["name"], value=message.get("data"))
                    elif message.get("event") == "end-file":
                        emit("ended", reason=message.get("reason"))
                        if message.get("reason") == "error":
                            emit("error", message=message.get("file_error", "Error de reproducción"))
                    elif message.get("error", "success") != "success":
                        emit("error", message=message["error"])
        except (OSError, ValueError) as error:
            emit("error", message=str(error))

    def handle(self, message):
        action = message.get("action")
        if action == "youtube_search":
            self.youtube_job("search", str(message.get("query", "")))
        elif action == "youtube_play":
            index = int(message["index"])
            if not 0 <= index < len(self.youtube_results):
                raise ValueError("Resultado de YouTube no válido")
            self.youtube_job("prepare", self.youtube_results[index]["id"], self.youtube_results[index])
        elif action == "youtube_cancel":
            self.cancel_youtube()
        elif action == "connect":
            base = message["server"].strip().rstrip("/") + "/"
            if urlsplit(base).scheme not in {"http", "https"} or not urlsplit(base).hostname:
                raise ValueError("Introduce una URL HTTP válida")
            with urlopen(urljoin(base, "catalog.json"), timeout=5) as response:
                data = response.read(2_000_001)
            if len(data) > 2_000_000:
                raise ValueError("Catálogo demasiado grande")
            tracks = json.loads(data)["tracks"]
            validated = []
            for track in tracks:
                url = urljoin(base, track["url"])
                if urlsplit(url).scheme not in {"http", "https"}:
                    raise ValueError("URL de canción no válida")
                validated.append({"title": str(track["title"]), "url": url})
            self.tracks = validated
            emit("catalog", tracks=self.tracks)
        elif action == "play":
            index = int(message["index"])
            if not 0 <= index < len(self.tracks):
                raise ValueError("Canción no válida")
            self.cancel_youtube()
            self.send(["loadfile", self.tracks[index]["url"], "replace"])
            self.send(["set_property", "pause", False])
            emit("track", title=self.tracks[index]["title"], url=self.tracks[index]["url"])
            self.inspector.start(self.tracks[index]["url"])
        elif action == "pause":
            self.send(["cycle", "pause"])
        elif action == "seek":
            self.send(["seek", max(0, float(message["seconds"])), "absolute"])
        elif action == "volume":
            self.send(["set_property", "volume", max(0, min(100, float(message["value"])))])
        elif action == "equalizer":
            filters, headroom = equalizer_filter(message["gains"])
            self.send(["set_property", "af", filters])
            emit("equalizer", headroom=headroom)
        else:
            raise ValueError("Acción desconocida")

    def cancel_youtube(self):
        with self.youtube_lock:
            self.youtube_generation += 1
            process = self.youtube_process
            self.youtube_process = None
            if process and process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            emit("youtube_status", busy=False, message="")

    def youtube_job(self, kind, value, track=None):
        self.cancel_youtube()
        with self.youtube_lock:
            generation = self.youtube_generation
            command = [sys.executable, str(Path(__file__).with_name("youtube.py")), kind, value, self.directory]
            process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                       text=True, start_new_session=True)
            self.youtube_process = process
            emit("youtube_status", busy=True, message="Buscando en YouTube…" if kind == "search" else "Preparando audio con yt-dlp…")

        def run():
            output, errors = process.communicate()
            with self.youtube_lock:
                if generation != self.youtube_generation:
                    return
                self.youtube_process = None
                try:
                    if process.returncode:
                        raise RuntimeError(errors[-1500:] or "Falló YouTube")
                    data = json.loads(output)
                    if kind == "search":
                        self.youtube_results = data
                        emit("youtube_results", tracks=data)
                    else:
                        url = Path(data).as_uri()
                        self.send(["loadfile", data, "replace"])
                        self.send(["set_property", "pause", False])
                        emit("track", title=track["title"], url=url)
                        self.inspector.start(url)
                    emit("youtube_status", busy=False, message="" if kind == "prepare" else f"{len(data)} resultados")
                except Exception as error:
                    emit("youtube_status", busy=False, message=str(error))
        threading.Thread(target=run, daemon=True).start()

    def close(self):
        self.cancel_youtube()
        self.inspector.close()
        self.player.terminate()
        try:
            self.player.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.player.kill()
            self.player.wait()
        self.socket.close()
        if self.monitor:
            self.monitor.close()


def main():
    def stop(signum, frame):
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    with tempfile.TemporaryDirectory(prefix="music-lan-") as directory:
        engine = None
        try:
            engine = Engine(directory)
            for line in sys.stdin:
                try:
                    engine.handle(json.loads(line))
                except Exception as error:
                    emit("error", message=str(error))
        except Exception as error:
            emit("error", message=str(error))
        finally:
            if engine:
                engine.close()


if __name__ == "__main__":
    main()
