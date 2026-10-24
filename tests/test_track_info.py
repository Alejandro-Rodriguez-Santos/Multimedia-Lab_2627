from array import array
import functools
from http.server import ThreadingHTTPServer
import math
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
from urllib.parse import quote
import wave

from client.track_info import Inspection
from server import Handler


class QuietHandler(Handler):
    def log_message(self, *args):
        pass


@unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "FFmpeg no instalado")
class TrackInfoTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.wav = self.root / "tono estéreo.wav"
        pcm = array("h")
        for i in range(48000):
            sample = round(0.5 * 32767 * math.sin(2 * math.pi * 1000 * i / 48000))
            pcm.extend([sample, sample])
        if sys.byteorder != "little":
            pcm.byteswap()
        with wave.open(str(self.wav), "wb") as output:
            output.setparams((2, 2, 48000, 0, "NONE", "not compressed"))
            output.writeframes(pcm.tobytes())
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(QuietHandler, directory=str(self.root)))
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def inspect(self, path):
        events = []
        url = f"http://127.0.0.1:{self.server.server_port}/{quote(path.name)}"
        job = Inspection(url, self.root, lambda event, **fields: events.append((event, fields)))
        self.addCleanup(job.cancel)
        job.thread.start()
        job.thread.join(timeout=20)
        self.assertFalse(job.thread.is_alive())
        self.assertNotIn("static_error", [event for event, _ in events], events)
        return dict(events)

    def test_full_track_levels_and_waveform_over_http(self):
        events = self.inspect(self.wav)
        info = events["metadata"]["data"]
        self.assertEqual(info["channels"], 2)
        self.assertEqual(info["sampleRate"], 48000)
        result = events["static_analysis"]["data"]
        self.assertAlmostEqual(result["rms"], -9, delta=0.2)
        self.assertAlmostEqual(result["peak"], -6, delta=0.2)
        self.assertAlmostEqual(result["crest"], 3, delta=0.2)
        self.assertAlmostEqual(result["duration"], 1, delta=0.01)
        self.assertEqual(len(result["waveform"]), 10)
        self.assertTrue(all(0.49 < value < 0.51 for value in result["waveform"]))

    def test_embedded_cover_and_tags(self):
        path = self.root / "cover.flac"
        image = self.root / "art.png"
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "color=c=teal:s=64x64",
                        "-frames:v", "1", str(image)], check=True, capture_output=True, timeout=10)
        subprocess.run(["ffmpeg", "-v", "error", "-i", str(self.wav), "-i", str(image),
                        "-map", "0:a", "-map", "1:v", "-c:a", "flac",
                        "-c:v", "copy", "-disposition:v", "attached_pic",
                        "-metadata", "title=Prueba", "-metadata", "artist=Artista", str(path)],
                       check=True, capture_output=True, timeout=10)
        events = self.inspect(path)
        self.assertEqual(events["metadata"]["data"]["artist"], "Artista")
        self.assertEqual(events["metadata"]["data"]["title"], "Prueba")
        self.assertEqual(events["cover"]["kind"], "Carátula")
        self.assertTrue(list(self.root.glob("*.jpg")))

    def test_cancelled_job_emits_nothing(self):
        events = []
        job = Inspection("http://127.0.0.1:1/missing", self.root, lambda *args, **kwargs: events.append(args))
        job.cancel()
        job.thread.start()
        job.thread.join(timeout=2)
        self.assertFalse(job.thread.is_alive())
        self.assertEqual(events, [])

    def test_video_frame_fallback(self):
        path = self.root / "video.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-i", str(self.wav), "-f", "lavfi", "-i",
                        "color=c=purple:s=64x64:r=10", "-t", "1", "-c:v", "mpeg4", "-c:a", "aac",
                        str(path)], check=True, capture_output=True, timeout=10)
        events = self.inspect(path)
        self.assertEqual(events["cover"]["kind"], "Fotograma del vídeo")
        self.assertGreater(len(events["static_analysis"]["data"]["waveform"]), 0)
