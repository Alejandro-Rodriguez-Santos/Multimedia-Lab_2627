"""Isolated PulseAudio/PipeWire monitor and stereo FFT, standard library only."""
from array import array
import cmath
import math
import os
import subprocess
import sys
import threading

RATE = 48000
SIZE = 4096
CENTERS = [20 * (1000 ** (i / 63)) for i in range(64)]
EQ_FREQUENCIES = [60, 170, 350, 1000, 3500, 10000]


def equalizer_filter(gains):
    if len(gains) != len(EQ_FREQUENCIES):
        raise ValueError("Se necesitan seis ganancias")
    gains = [float(gain) for gain in gains]
    if any(not math.isfinite(gain) or abs(gain) > 12 for gain in gains):
        raise ValueError("Ganancias entre -12 y +12 dB")
    # Conservative headroom for overlapping positive filters.
    headroom = sum(max(0, gain) for gain in gains)
    filters = [f"volume={-headroom}dB"]
    filters += [f"equalizer=f={frequency}:t=o:w=1:g={gain}"
                for frequency, gain in zip(EQ_FREQUENCIES, gains)]
    return "lavfi=[" + ",".join(filters) + "]", headroom


class Spectrum:
    def __init__(self):
        self.window = [0.5 - 0.5 * math.cos(2 * math.pi * i / (SIZE - 1)) for i in range(SIZE)]
        self.scale = sum(self.window)
        bits = SIZE.bit_length() - 1
        self.order = [int(f"{i:0{bits}b}"[::-1], 2) for i in range(SIZE)]
        self.twiddles = {}
        length = 2
        while length <= SIZE:
            self.twiddles[length] = [cmath.exp(-2j * math.pi * i / length) for i in range(length // 2)]
            length *= 2

    def fft(self, samples):
        values = [complex(samples[i] * self.window[i]) for i in self.order]
        for length, weights in self.twiddles.items():
            half = length // 2
            for start in range(0, SIZE, length):
                for offset, weight in enumerate(weights):
                    a = start + offset
                    b = a + half
                    product = weight * values[b]
                    values[b] = values[a] - product
                    values[a] += product
        return values[:SIZE // 2 + 1]

    def analyze(self, pcm):
        samples = array("h")
        samples.frombytes(pcm)
        if sys.byteorder != "little":
            samples.byteswap()
        left = [sample / 32768 for sample in samples[::2]]
        right = [sample / 32768 for sample in samples[1::2]]
        a, b = self.fft(left), self.fft(right)
        powers = [(abs(x) ** 2 + abs(y) ** 2) / 2 for x, y in zip(a, b)]
        db = lambda value: max(-96, 20 * math.log10(max(value, 1e-12)))
        bars = []
        for frequency in CENTERS:
            low = max(1, int(frequency / (1000 ** (0.5 / 63)) * SIZE / RATE))
            high = max(low + 1, int(frequency * (1000 ** (0.5 / 63)) * SIZE / RATE) + 1)
            amplitude = 2 * math.sqrt(max(powers[low:high], default=0)) / self.scale
            bars.append(round(max(0, min(1, (db(amplitude) + 72) / 72)), 4))
        ranges = [(20, 250), (250, 4000), (4000, 20000)]
        energies = [sum(power for i, power in enumerate(powers) if low <= i * RATE / SIZE < high)
                    for low, high in ranges]
        total = sum(energies)
        rms = math.sqrt(sum(x * x for x in left + right) / (2 * SIZE))
        peak = max(abs(x) for x in left + right)
        dominant = max(range(1, len(powers)), key=powers.__getitem__)
        return {"bars": bars, "bands": [round(x / total * 100, 1) if total > 1e-12 else 0 for x in energies],
                "rms": round(db(rms), 1), "peak": round(db(peak), 1),
                "dominant": round(dominant * RATE / SIZE) if rms > 1e-5 else 0}


class AudioMonitor:
    def __init__(self, emit, output=None):
        self.emit = emit
        self.modules = []
        self.capture = None
        self.worker = None
        self.stopping = False
        self.name = f"music_lan_{os.getpid()}"
        try:
            target = output or self.pactl("get-default-sink")
            self.modules.append(self.pactl("load-module", "module-null-sink", f"sink_name={self.name}",
                                            "rate=48000", "channels=2", "sink_properties=device.description=Reproductor-LAN"))
            self.modules.append(self.pactl("load-module", "module-loopback", f"source={self.name}.monitor",
                                           f"sink={target}", "latency_msec=30", "source_dont_move=true"))
            self.capture = subprocess.Popen(["parec", f"--device={self.name}.monitor", "--raw",
                                             "--format=s16le", "--rate=48000", "--channels=2",
                                             "--latency-msec=50"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            self.worker = threading.Thread(target=self.run, daemon=True)
            self.worker.start()
        except Exception:
            self.close()
            raise

    @staticmethod
    def pactl(*arguments):
        return subprocess.check_output(["pactl", *arguments], text=True, stderr=subprocess.PIPE, timeout=4).strip()

    def run(self):
        analyzer = Spectrum()
        try:
            while not self.stopping:
                pcm = self.capture.stdout.read(SIZE * 4)
                if len(pcm) != SIZE * 4:
                    break
                self.emit("spectrum", **analyzer.analyze(pcm))
        except (OSError, ValueError):
            pass
        finally:
            if not self.stopping:
                self.emit("analysis_status", available=False, message="La captura de audio se ha detenido")

    def close(self):
        self.stopping = True
        if self.capture:
            self.capture.terminate()
            try:
                self.capture.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.capture.kill()
                self.capture.wait()
            if self.worker:
                self.worker.join(timeout=2)
            self.capture.stdout.close()
        for module in reversed(self.modules):
            try:
                self.pactl("unload-module", module)
            except (OSError, subprocess.SubprocessError):
                pass
        self.modules.clear()
