#!/usr/bin/env python3
"""Servidor LAN de audio y catálogo, sin dependencias externas."""
import argparse
import functools
import json
import re
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import quote, urlsplit

MEDIA_FORMATS = {".mp3", ".m4a", ".opus", ".ogg", ".wav", ".flac", ".mp4", ".webm", ".mkv"}


class Handler(SimpleHTTPRequestHandler):
    def send_head(self):
        self.remaining = None
        if urlsplit(self.path).path == "/catalog.json":
            root = Path(self.directory).resolve()
            tracks = []
            for path in sorted(root.rglob("*")):
                if (path.is_file() and path.suffix.lower() in MEDIA_FORMATS
                        and path.resolve().is_relative_to(root)):
                    relative = path.relative_to(root).as_posix()
                    tracks.append({"title": path.stem, "url": quote(relative)})
            body = json.dumps({"tracks": tracks}, ensure_ascii=False).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)
            return None

        path = Path(self.translate_path(self.path)).resolve()
        if not path.is_relative_to(Path(self.directory).resolve()):
            self.send_error(HTTPStatus.FORBIDDEN)
            return None
        if not path.is_file():
            self.send_error(HTTPStatus.NOT_FOUND)
            return None
        try:
            stream = path.open("rb")
        except OSError:
            self.send_error(HTTPStatus.NOT_FOUND)
            return None
        size = path.stat().st_size
        start, end = 0, size - 1
        value = self.headers.get("Range")
        # If-Range is conservatively treated as a full-file request.
        if self.headers.get("If-Range"):
            value = None
        if value:
            match = re.fullmatch(r"bytes=(\d*)-(\d*)", value)
            try:
                if not match or not any(match.groups()):
                    raise ValueError()
                first, last = match.groups()
                if first:
                    start = int(first)
                    end = min(int(last), end) if last else end
                else:
                    length = int(last)
                    if length <= 0:
                        raise ValueError()
                    start = max(0, size - length)
                if start > end or start >= size:
                    raise ValueError()
            except ValueError:
                stream.close()
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{size}")
                self.send_header("Content-Length", "0")
                self.end_headers()
                return None
        self.send_response(206 if value else 200)
        self.send_header("Content-Type", self.guess_type(str(path)))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if value:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        stream.seek(start)
        self.remaining = end - start + 1
        return stream

    def copyfile(self, source, outputfile):
        try:
            while self.remaining > 0:
                chunk = source.read(min(64 * 1024, self.remaining))
                if not chunk:
                    break
                outputfile.write(chunk)
                self.remaining -= len(chunk)
        except (BrokenPipeError, ConnectionResetError):
            pass  # Seeking or closing the player cancels an HTTP request.


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--media", type=Path, default=Path(__file__).parent / "media")
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=8080)
    args = parser.parse_args()
    if not args.media.is_dir():
        parser.error("La carpeta de audio no existe")
    server = ThreadingHTTPServer((args.host, args.port),
                                functools.partial(Handler, directory=str(args.media.resolve())))
    print(f"Sirviendo {args.media.resolve()} en el puerto {args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
