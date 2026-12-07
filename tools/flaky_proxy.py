#!/usr/bin/env python3
"""Local proxy for the sample video that can cut the network on demand.

Why: the browser pane has no "offline" switch, so the manual checklist uses this to
simulate a network drop against the real <video> element and the real reachability probe.

Run:      python3 tools/flaky_proxy.py [--port 8100] [--kbps 700] [--file clip.mp4]
Video:    http://localhost:8100/video.mp4   (Range, HEAD and CORS supported)
Control:  curl localhost:8100/ctl/down      cut every connection, refuse new ones
          curl localhost:8100/ctl/up        restore
          curl 'localhost:8100/ctl/throttle?kbps=700'   0 = unlimited
          curl localhost:8100/ctl/status

The throttle keeps the browser from buffering the whole 276 MB file at once, so the
buffer runs out within seconds of a drop. The video's average bitrate is ~435 KB/s.
Without --file it streams the public sample from the host in lib/core/config.dart and stores
nothing. That host serves only ~330 KB/s, below the video's bitrate, so playback never builds a
buffer; for drop tests use --file with a short local clip, e.g.
  ffmpeg -f lavfi -i testsrc2=size=640x360:rate=30 -f lavfi -i sine -t 240 -c:v libx264 \\
         -b:v 1000k -pix_fmt yuv420p -g 30 -c:a aac -movflags +faststart clip.mp4
"""

import argparse
import http.client
import os
import re
import socket
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

UPSTREAM_HOST = "distribution.bbb3d.renderfarming.net"
UPSTREAM_PATH = "/video/mp4/bbb_sunflower_1080p_30fps_normal.mp4"
FORWARD = ("Content-Type", "Content-Length", "Content-Range", "Accept-Ranges",
           "Last-Modified", "ETag")

down = threading.Event()
state = {"kbps": 700, "file": None}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (time.strftime("%H:%M:%S"), fmt % args))

    def finish(self):
        try:
            super().finish()
        except OSError:
            pass

    def _kill(self):
        """Drop the TCP connection without an HTTP answer, like a lost network."""
        self.close_connection = True
        try:
            self.request.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def _cors(self):
        # no-store: the browser must never replay cached bytes of an earlier clip.
        self.send_header("Cache-Control", "no-store")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Range")
        self.send_header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        self.send_header("Access-Control-Expose-Headers",
                         "Content-Length, Content-Range, Accept-Ranges")

    def _text(self, body):
        data = (body + "\n").encode()
        self.send_response(200)
        self._cors()
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        if down.is_set():
            return self._kill()
        self.send_response(204)
        self._cors()
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_HEAD(self):
        self._serve(head=True)

    def do_GET(self):
        self._serve(head=False)

    def _serve(self, head):
        url = urlparse(self.path)
        if url.path.startswith("/ctl/"):
            return self._control(url)
        if down.is_set():
            return self._kill()
        if url.path != "/video.mp4":
            self.send_error(404)
            return
        if state["file"]:
            return self._serve_file(head)
        headers = {}
        if self.headers.get("Range"):
            headers["Range"] = self.headers["Range"]
        try:
            conn = http.client.HTTPSConnection(UPSTREAM_HOST, timeout=15)
            conn.request("HEAD" if head else "GET", UPSTREAM_PATH, headers=headers)
            resp = conn.getresponse()
        except OSError as e:
            self.send_error(502, str(e))
            return
        self.send_response(resp.status)
        self._cors()
        for name in FORWARD:
            if resp.getheader(name):
                self.send_header(name, resp.getheader(name))
        self.end_headers()
        if head:
            return
        try:
            while True:
                chunk = resp.read(16384)
                if not chunk:
                    break
                if down.is_set():
                    return self._kill()
                self.wfile.write(chunk)
                if state["kbps"] > 0:
                    time.sleep(len(chunk) / (state["kbps"] * 1024))
        except OSError:
            pass  # the browser closed the stream (seek or stop)
        finally:
            conn.close()

    def _serve_file(self, head):
        size = os.path.getsize(state["file"])
        start, end, status = 0, size - 1, 200
        m = re.match(r"bytes=(\d*)-(\d*)$", self.headers.get("Range", ""))
        if m and (m.group(1) or m.group(2)):
            if m.group(1):
                start = int(m.group(1))
                end = int(m.group(2)) if m.group(2) else size - 1
            else:  # suffix range: the last N bytes
                start = max(0, size - int(m.group(2)))
            end = min(end, size - 1)
            if start > end:
                self.send_response(416)
                self._cors()
                self.send_header("Content-Range", "bytes */%d" % size)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            status = 206
        self.send_response(status)
        self._cors()
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if status == 206:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.end_headers()
        if head:
            return
        try:
            with open(state["file"], "rb") as f:
                f.seek(start)
                left = end - start + 1
                while left > 0:
                    chunk = f.read(min(16384, left))
                    if not chunk:
                        break
                    if down.is_set():
                        return self._kill()
                    self.wfile.write(chunk)
                    left -= len(chunk)
                    if state["kbps"] > 0:
                        time.sleep(len(chunk) / (state["kbps"] * 1024))
        except OSError:
            pass  # the browser closed the stream (seek or stop)

    def _control(self, url):
        cmd = url.path[len("/ctl/"):]
        if cmd == "down":
            down.set()
        elif cmd == "up":
            down.clear()
        elif cmd == "throttle":
            state["kbps"] = int(parse_qs(url.query).get("kbps", ["0"])[0])
        elif cmd != "status":
            self.send_error(404)
            return
        self._text("down" if down.is_set() else "up, kbps=%d" % state["kbps"])


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--port", type=int, default=8100)
    ap.add_argument("--kbps", type=int, default=700)
    ap.add_argument("--file", help="serve this local mp4 instead of the sample")
    args = ap.parse_args()
    state["kbps"] = args.kbps
    state["file"] = args.file
    ThreadingHTTPServer.daemon_threads = True
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print("flaky proxy on http://localhost:%d/video.mp4" % args.port, flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
