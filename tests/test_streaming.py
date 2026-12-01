import functools
import json
import os
from pathlib import Path
import queue
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import wave

from http.server import ThreadingHTTPServer
from server import Handler


class QuietHandler(Handler):
    def log_message(self, *args):
        pass


class StreamingTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        (root / "prueba con espacios.mp3").write_bytes(bytes(range(256)) * 8)
        with wave.open(str(root / "silencio.wav"), "wb") as audio:
            audio.setparams((1, 2, 44100, 0, "NONE", "not compressed"))
            audio.writeframes(b"\x00\x00" * 44100 * 8)
        self.server = ThreadingHTTPServer(("127.0.0.1", 0),
                                         functools.partial(QuietHandler, directory=str(root)))
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.base = f"http://127.0.0.1:{self.server.server_port}"

    def test_catalog_and_ranges(self):
        with urlopen(self.base + "/catalog.json") as response:
            tracks = json.load(response)["tracks"]
        self.assertEqual(len(tracks), 2)
        self.assertEqual(tracks[0]["url"], "prueba%20con%20espacios.mp3")
        url = self.base + "/" + tracks[0]["url"]
        for value, expected in [("bytes=100-199", bytes(range(100, 200))),
                                ("bytes=-10", bytes(range(246, 256))),
                                ("bytes=2040-", bytes(range(248, 256)))]:
            with urlopen(Request(url, headers={"Range": value})) as response:
                self.assertEqual(response.status, 206)
                self.assertEqual(response.read(), expected)
                self.assertIn("Content-Range", response.headers)
        with urlopen(Request(url, method="HEAD")) as response:
            self.assertEqual(response.headers["Content-Length"], "2048")
            self.assertEqual(response.read(), b"")
        with self.assertRaises(HTTPError) as error:
            urlopen(Request(url, headers={"Range": "bytes=9999-"}))
        self.assertEqual(error.exception.code, 416)
        error.exception.close()

    def test_symlinks_cannot_expose_files_outside_media(self):
        with tempfile.TemporaryDirectory() as outside:
            secret = Path(outside) / "private.mp3"
            secret.write_text("private")
            (Path(self.temp.name) / "leak.mp3").symlink_to(secret)
            with urlopen(self.base + "/catalog.json") as response:
                self.assertNotIn("leak.mp3", response.read().decode())
            with self.assertRaises(HTTPError) as error:
                urlopen(self.base + "/leak.mp3")
            self.assertEqual(error.exception.code, 403)
            error.exception.close()

    @unittest.skipUnless(shutil.which("mpv"), "mpv no instalado")
    def test_engine_play_pause_seek_and_shutdown(self):
        engine = Path(__file__).resolve().parents[1] / "client" / "engine.py"
        process = subprocess.Popen([sys.executable, str(engine)], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                                    env={**os.environ, "MUSIC_LAN_NULL_AUDIO": "1"})
        def cleanup():
            if process.poll() is None:
                process.kill()
                process.wait()
            for stream in (process.stdin, process.stdout, process.stderr):
                stream.close()
        self.addCleanup(cleanup)
        events = queue.Queue()
        def collect():
            for line in process.stdout:
                events.put(json.loads(line))
        reader = threading.Thread(target=collect, daemon=True)
        reader.start()

        def wait_for(predicate):
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                try:
                    event = events.get(timeout=max(0.01, deadline - time.monotonic()))
                except queue.Empty:
                    break
                self.assertNotEqual(event["event"], "error", event)
                if predicate(event):
                    return event
            self.fail("El motor no emitió el evento esperado")

        def send(**message):
            process.stdin.write(json.dumps(message) + "\n")
            process.stdin.flush()

        wait_for(lambda e: e["event"] == "ready")
        send(action="connect", server=self.base)
        catalog = wait_for(lambda e: e["event"] == "catalog")
        index = next(i for i, track in enumerate(catalog["tracks"])
                     if track["title"] == "silencio")
        send(action="play", index=index)
        wait_for(lambda e: e.get("name") == "time-pos" and (e.get("value") or 0) > 0)
        send(action="pause")
        wait_for(lambda e: e.get("name") == "pause" and e.get("value") is True)
        send(action="seek", seconds=4)
        wait_for(lambda e: e.get("name") == "time-pos" and (e.get("value") or 0) >= 3.9)
        send(action="volume", value=25)
        wait_for(lambda e: e.get("name") == "volume" and e.get("value") == 25)
        send(action="equalizer", gains=[6, 3, 0, -1, 0, 0])
        wait_for(lambda e: e.get("event") == "equalizer" and e.get("headroom") == 9)
        send(action="pause")
        wait_for(lambda e: e.get("name") == "pause" and e.get("value") is False)
        process.stdin.close()
        self.assertEqual(process.wait(timeout=5), 0)
        reader.join(timeout=2)


if __name__ == "__main__":
    unittest.main()
