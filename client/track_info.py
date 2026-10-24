"""Cancellable, whole-track inspection, independent of playback and its EQ."""
from array import array
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
import threading


class Inspection:
    def __init__(self, url, directory, emit):
        self.url = url
        self.directory = Path(directory)
        self.emit = emit
        self.cancelled = threading.Event()
        self.lock = threading.Lock()
        self.process = None
        self.thread = threading.Thread(target=self.work, daemon=True)

    def publish(self, event, **fields):
        if not self.cancelled.is_set():
            self.emit(event, url=self.url, **fields)

    def spawn(self, command):
        with self.lock:
            if self.cancelled.is_set():
                raise InterruptedError()
            self.process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            return self.process

    def run(self, command, timeout=20):
        process = self.spawn(command)
        try:
            output, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            process.communicate()
            raise RuntimeError("Se agotó el tiempo de lectura del archivo")
        if process.returncode:
            raise RuntimeError("FFmpeg no pudo leer este archivo")
        return output

    def cancel(self):
        self.cancelled.set()
        with self.lock:
            if self.process and self.process.poll() is None:
                self.process.terminate()

    def work(self):
        try:
            info = json.loads(self.run(["ffprobe", "-v", "error", "-rw_timeout", "5000000",
                                       "-show_format", "-show_streams", "-of", "json", self.url]))
            streams = info.get("streams", [])
            audio = next((s for s in streams if s.get("codec_type") == "audio"), None)
            if audio is None:
                raise ValueError("El archivo no contiene audio")
            container = info.get("format", {})
            tags = {k.lower(): v for k, v in {**container.get("tags", {}), **audio.get("tags", {})}.items()}
            number = lambda value: float(value) if value not in (None, "N/A", "") else 0
            duration = number(container.get("duration") or audio.get("duration"))
            metadata = {
                "title": tags.get("title", ""), "artist": tags.get("artist", "Artista desconocido"),
                "album": tags.get("album", "Archivo de tu biblioteca"), "duration": duration,
                "codec": audio.get("codec_name", "—").upper(),
                "sampleRate": int(audio.get("sample_rate", 0)), "channels": int(audio.get("channels", 0)),
                "bitrate": round(number(audio.get("bit_rate")) / 1000),
                "size": round(number(container.get("size")) / 1_000_000, 1),
            }
            self.publish("metadata", data=metadata)
            videos = [s for s in streams if s.get("codec_type") == "video"]
            cover = next((s for s in videos if s.get("disposition", {}).get("attached_pic")), None)
            if cover is None and videos:
                cover = videos[0]
            if cover:
                destination = self.directory / (hashlib.sha256(self.url.encode()).hexdigest() + ".jpg")
                command = ["ffmpeg", "-v", "error", "-y", "-rw_timeout", "5000000"]
                if not cover.get("disposition", {}).get("attached_pic") and duration > 3:
                    command += ["-ss", str(min(10, duration * 0.1))]
                command += ["-i", self.url, "-map", f"0:{cover['index']}", "-frames:v", "1",
                            "-vf", "scale=600:600:force_original_aspect_ratio=decrease", str(destination)]
                try:
                    self.run(command)
                    self.publish("cover", source=destination.as_uri(),
                                 kind="Carátula" if cover.get("disposition", {}).get("attached_pic") else "Fotograma del vídeo")
                except RuntimeError:
                    pass  # A missing cover must not prevent audio analysis.

            self.publish("static_progress", progress=0)
            process = self.spawn(["ffmpeg", "-v", "error", "-rw_timeout", "5000000", "-i", self.url,
                                  "-map", f"0:{audio['index']}", "-vn", "-ac", "2", "-ar", "48000",
                                  "-f", "f32le", "pipe:1"])
            count, squares, peak, envelope = 0, 0.0, 0.0, []
            try:
                while not self.cancelled.is_set():
                    data = process.stdout.read(4800 * 2 * 4)
                    if not data:
                        break
                    values = array("f")
                    values.frombytes(data)
                    if sys.byteorder != "little":
                        values.byteswap()
                    local_peak = max(abs(x) for x in values)
                    peak = max(peak, local_peak)
                    squares += sum(x * x for x in values)
                    count += len(values)
                    envelope.append(local_peak)
                    if len(envelope) % 30 == 0:
                        self.publish("static_progress", progress=min(0.99, count / (96000 * duration)) if duration else -1)
                process.wait(timeout=8)
                if self.cancelled.is_set():
                    return
                if process.returncode or not count:
                    raise RuntimeError("No se pudo completar el análisis del audio")
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                process.stdout.close()
            length = min(240, len(envelope))
            waveform = [max(envelope[i * len(envelope) // length:(i + 1) * len(envelope) // length]) for i in range(length)]
            db = lambda x: round(max(-96, 20 * math.log10(max(x, 1e-12))), 1)
            rms = math.sqrt(squares / count)
            self.publish("static_analysis", data={"waveform": waveform, "rms": db(rms), "peak": db(peak),
                                                    "crest": round(20 * math.log10(peak / rms), 1) if rms else 0,
                                                    "duration": count / 96000})
        except InterruptedError:
            pass
        except Exception as error:
            self.publish("static_error", message=str(error))


class TrackInspector:
    def __init__(self, directory, emit):
        self.directory, self.emit = directory, emit
        self.jobs = []

    def start(self, url):
        for job in self.jobs:
            job.cancel()
        self.jobs = [job for job in self.jobs if job.thread.is_alive()]
        job = Inspection(url, self.directory, self.emit)
        self.jobs.append(job)
        job.thread.start()

    def close(self):
        for job in self.jobs:
            job.cancel()
        for job in self.jobs:
            job.thread.join(timeout=10)
