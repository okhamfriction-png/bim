#!/usr/bin/env python3
"""Sert Bim sur ce Mac, à http://localhost:8798/ et nulle part ailleurs (bin/local.sh)."""
import functools
import http.server
import os


class Page(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        # Le bureau d'abord ; « ?mobile=1 » garde la version téléphone.
        if self.path == "/":
            self.send_response(302)
            self.send_header("Location", "/bureau/")
            self.end_headers()
            return
        super().do_GET()

    def end_headers(self):
        # Une nouvelle version se voit au premier rechargement.
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    la = os.path.join(os.path.dirname(os.path.abspath(__file__)), "local")
    http.server.ThreadingHTTPServer(("127.0.0.1", 8798), functools.partial(Page, directory=la)).serve_forever()
