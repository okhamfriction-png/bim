#!/usr/bin/env python3
"""Sert Bim sur ce Mac, à http://localhost:8798/ et nulle part ailleurs (bin/local.sh).

Au démarrage, ce qui occupe déjà cette adresse est refermé, quelle que soit la session qui l'avait ouvert : Marouane
retrouve toujours la même adresse, où son navigateur garde la liaison à ses données.
  local.py            sert, jusqu'à ce qu'on l'arrête
  local.py --rouvrir  referme, rouvre en arrière-plan et vérifie que la page répond
"""
import functools
import http.server
import json
import os
import signal
import subprocess
import sys
import time
import urllib.request

PORT = 8798
ADRESSE = f"localhost:{PORT}"


def occupants():
    """Les programmes qui écoutent sur ce port (pas les navigateurs qui le regardent)."""
    r = subprocess.run(["/usr/sbin/lsof", "-nP", "-t", f"-iTCP:{PORT}", "-sTCP:LISTEN"], capture_output=True, text=True)
    return [int(p) for p in r.stdout.split() if int(p) != os.getpid()]


def liberer():
    for _ in range(50):
        pids = occupants()
        if not pids:
            return
        for p in pids:
            try:
                os.kill(p, signal.SIGTERM)
            except ProcessLookupError:
                pass
        time.sleep(.1)
    sys.exit(f"Le port {PORT} reste occupé (programme {', '.join(map(str, occupants()))}).")


class Page(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        # 127.0.0.1 serait une autre adresse pour le navigateur, sans la liaison : toujours « localhost ».
        hote = self.headers.get("Host", ADRESSE)
        # Le bureau d'abord ; « ?mobile=1 » garde la version téléphone.
        ou = "/bureau/" if self.path == "/" else self.path
        if hote != ADRESSE or ou != self.path:
            self.send_response(302)
            self.send_header("Location", f"http://{ADRESSE}/{ou.lstrip('/')}")
            self.end_headers()
            return
        super().do_GET()

    def end_headers(self):
        # Une nouvelle version se voit au premier rechargement.
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


class Serveur(http.server.ThreadingHTTPServer):
    allow_reuse_address = True


def servir():
    liberer()
    la = os.path.join(os.path.dirname(os.path.abspath(__file__)), "local")
    Serveur(("127.0.0.1", PORT), functools.partial(Page, directory=la)).serve_forever()


def rouvrir():
    liberer()
    subprocess.Popen([sys.executable, os.path.abspath(__file__)], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(50):
        try:
            with urllib.request.urlopen(f"http://{ADRESSE}/version.json", timeout=2) as r:
                print(f"Bim {json.load(r)['version']} sur http://{ADRESSE}/")
                return
        except OSError:
            time.sleep(.1)
    sys.exit(f"http://{ADRESSE}/ ne répond pas.")


if __name__ == "__main__":
    rouvrir() if "--rouvrir" in sys.argv else servir()
