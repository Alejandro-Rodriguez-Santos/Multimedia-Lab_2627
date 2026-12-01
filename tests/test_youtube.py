import unittest
from unittest.mock import patch

from client.youtube import extract_results, search, video_url


class YouTubeTest(unittest.TestCase):
    def test_nested_results_deduplicate_and_preserve_order(self):
        video = {"videoRenderer": {"videoId": "abcdefghijk", "title": {"runs": [{"text": "A"}, {"text": " song"}]},
                                   "longBylineText": {"runs": [{"text": "Artist"}]},
                                   "lengthText": {"simpleText": "3:42"}}}
        results = extract_results({"contents": [video, {"nested": [video]}, {"videoRenderer": {"videoId": "invalid"}}]})
        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["title"], "A song")
        self.assertEqual(results[0]["author"], "Artist")
        self.assertEqual(results[0]["durationText"], "3:42")
        self.assertEqual(extract_results([video], limit=0), [])

    def test_video_url_validation(self):
        for value in ["--exec=bad", "https://example.com", "../../bad", None]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                video_url(value)

    def test_search_decodes_initial_data(self):
        import json
        data = {"videoRenderer": {"videoId": "abcdefghijk", "title": {"simpleText": "Music"}}}
        with patch("client.youtube.urlopen") as request:
            request.return_value.__enter__.return_value.read.return_value = ("<script>var ytInitialData = " + json.dumps(data) + ";</script>").encode()
            self.assertEqual(search("music")[0]["title"], "Music")

    def test_empty_search_rejected(self):
        with self.assertRaises(ValueError):
            search("  ")
