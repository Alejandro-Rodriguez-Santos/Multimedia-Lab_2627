"""Opt-in integration test: routes a tone to a silent sink, never to speakers."""
from array import array
import math
import os
from pathlib import Path
import queue
import subprocess
import sys
import tempfile
import unittest
import wave

from client.audio_analysis import AudioMonitor, RATE


@unittest.skipUnless(os.environ.get("MUSIC_LAN_TEST_PULSE") == "1", "Prueba PulseAudio opt-in")
class MonitorTest(unittest.TestCase):
    def test_actual_player_monitor_and_cleanup(self):
        output = f"music_lan_test_output_{os.getpid()}"
        module = AudioMonitor.pactl("load-module", "module-null-sink", f"sink_name={output}")
        self.addCleanup(AudioMonitor.pactl, "unload-module", module)
        events = queue.Queue()
        monitor = AudioMonitor(lambda event, **fields: events.put((event, fields)), output=output)
        try:
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "tone.wav"
                pcm = array("h", [int(8000 * math.sin(2 * math.pi * 1000 * i / RATE)) for i in range(RATE * 2)])
                if sys.byteorder != "little":
                    pcm.byteswap()
                with wave.open(str(path), "wb") as audio:
                    audio.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
                    audio.writeframes(pcm.tobytes())
                subprocess.run(["mpv", "--no-config", "--no-video", "--no-terminal",
                                f"--audio-device=pulse/{monitor.name}", str(path)],
                               check=True, timeout=8, capture_output=True)
                measured = []
                while not events.empty():
                    event, fields = events.get_nowait()
                    if event == "spectrum" and fields["rms"] > -30:
                        measured.append(fields)
                self.assertGreater(len(measured), 3)
                self.assertTrue(any(frame["bands"][1] > 99 for frame in measured))
        finally:
            monitor.close()
        self.assertNotIn(monitor.name, AudioMonitor.pactl("list", "short", "sinks"))
