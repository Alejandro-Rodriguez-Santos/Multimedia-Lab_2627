"""YouTube search adapted from ytsurf's fetch_search_results (GPL-3.0).

Source: Stan-breaks/ytsurf, commit 5f056b3ff77cbdf05bb057bcca527606c3d97030.
Python adaptation: recursive videoRenderer extraction, bounded results;
yt-dlp fallback and temporary audio preparation added for Reproductor LAN.
See third_party/ytsurf/NOTICE.md and LICENSE.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def video_url(identifier):
    if not isinstance(identifier, str) or not re.fullmatch(r"[A-Za-z0-9_-]{11}", identifier):
        raise ValueError("Identificador de YouTube no válido")
    return "https://www.youtube.com/watch?v=" + identifier


def extract_results(data, limit=20):
    """Port of ytsurf's recursive jq videoRenderer projection."""
    results, seen = [], set()

    def text(value):
        return value.get("simpleText") or "".join(run.get("text", "") for run in value.get("runs", []))

    def walk(node):
        if len(results) >= limit:
            return
        if isinstance(node, dict):
            video = node.get("videoRenderer")
            if video:
                identifier = video.get("videoId", "")
                if re.fullmatch(r"[A-Za-z0-9_-]{11}", identifier) and identifier not in seen:
                    seen.add(identifier)
                    results.append({"id": identifier, "url": video_url(identifier),
                                    "title": text(video.get("title", {})),
                                    "author": text(video.get("longBylineText", {})),
                                    "durationText": text(video.get("lengthText", {})) or "En directo"})
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)
    walk(data)
    return results


def search(query):
    query = query.strip()
    if not query or len(query) > 300:
        raise ValueError("Introduce una búsqueda de entre 1 y 300 caracteres")
    try:
        url = "https://www.youtube.com/results?" + urlencode({"search_query": query, "sp": "EgIQAQ%3D%3D", "hl": "en", "gl": "US"})
        with urlopen(Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=20) as response:
            html = response.read(8_000_000).decode("utf-8")
        match = re.search(r"var ytInitialData\s*=\s*", html)
        if match:
            data, _ = json.JSONDecoder().raw_decode(html[match.end():])
            results = extract_results(data)
            if results:
                return results
    except (OSError, ValueError):
        pass
    result = subprocess.run(["yt-dlp", "--ignore-config", "--flat-playlist", "--dump-single-json",
                             "--no-warnings", "--socket-timeout", "15", "--", "ytsearch20:" + query],
                            capture_output=True, text=True, timeout=90)
    if result.returncode:
        raise RuntimeError(result.stderr[-1500:] or "No se pudo buscar en YouTube")
    return [{"id": entry["id"], "url": video_url(entry["id"]), "title": entry.get("title", "Sin título"),
             "author": entry.get("channel") or entry.get("uploader") or "YouTube",
             "durationText": str(entry.get("duration_string") or "")}
            for entry in json.loads(result.stdout).get("entries", []) if entry][:20]


def prepare(identifier, directory):
    url = video_url(identifier)
    target = str(Path(directory) / (identifier + ".%(ext)s"))
    result = subprocess.run(["yt-dlp", "--ignore-config", "--no-playlist", "--no-progress", "--embed-metadata",
                             "--socket-timeout", "15", "--retries", "2", "--max-filesize", "200M",
                             "--match-filter", "!is_live & duration < 1800", "--format", "bestaudio/best",
                             "--print", "after_move:filepath", "--output", target, "--", url],
                            capture_output=True, text=True, timeout=240)
    if result.returncode:
        raise RuntimeError(result.stderr[-1500:] or "No se pudo preparar el audio")
    paths = result.stdout.strip().splitlines()
    if not paths or not Path(paths[-1]).is_file():
        raise RuntimeError("Audio no disponible: se admiten vídeos de menos de 30 minutos, no directos")
    return str(Path(paths[-1]).resolve())


if __name__ == "__main__":
    try:
        value = search(sys.argv[2]) if sys.argv[1] == "search" else prepare(sys.argv[2], sys.argv[3])
        print(json.dumps(value))
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
