from array import array
import math
import sys
import unittest

from client.audio_analysis import RATE, SIZE, Spectrum, equalizer_filter


class AnalysisTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.analyzer = Spectrum()

    def tone(self, frequency, opposite=False):
        pcm = array("h")
        for i in range(SIZE):
            sample = round(0.5 * 32767 * math.sin(2 * math.pi * frequency * i / RATE))
            pcm.extend([sample, -sample if opposite else sample])
        if sys.byteorder != "little":
            pcm.byteswap()
        return self.analyzer.analyze(pcm.tobytes())

    def test_silence(self):
        result = self.analyzer.analyze(bytes(SIZE * 4))
        self.assertEqual(result["bars"], [0] * 64)
        self.assertEqual(result["bands"], [0, 0, 0])
        self.assertEqual(result["dominant"], 0)

    def test_frequency_energy_and_levels(self):
        for frequency, band in [(94, 0), (1000, 1), (8010, 2)]:
            with self.subTest(frequency=frequency):
                result = self.tone(frequency)
                self.assertAlmostEqual(result["dominant"], frequency, delta=RATE / SIZE)
                self.assertGreater(result["bands"][band], 99)
                self.assertAlmostEqual(result["peak"], -6, delta=0.2)
                self.assertAlmostEqual(result["rms"], -9, delta=0.2)

    def test_stereo_phase_does_not_cancel_spectrum(self):
        self.assertEqual(self.tone(1000)["bars"], self.tone(1000, opposite=True)["bars"])

    def test_eq_headroom_and_invalid_gains(self):
        filters, headroom = equalizer_filter([6, 3, 0, -1, 0, 0])
        self.assertEqual(headroom, 9)
        self.assertIn("volume=-9.0dB", filters)
        for gains in ([0], [99] * 6, [float("nan")] * 6):
            with self.assertRaises(ValueError):
                equalizer_filter(gains)
