# Recebe scripts exportados do Roblox Studio (POST JSON [{path, class, source}]) e grava como arquivos .luau.
# Uso: python -I export_receiver.py <pasta_destino>   (escuta só em 127.0.0.1:8766)
import json, os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = os.path.abspath(sys.argv[1])
SUFFIX = {"Script": ".server.luau", "LocalScript": ".client.luau", "ModuleScript": ".luau"}


def safe(part: str) -> str:
    bad = '<>:"/\\|?*'
    return "".join("_" if c in bad else c for c in part).strip() or "_"


class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        items = json.loads(self.rfile.read(n).decode("utf-8"))
        wrote = 0
        for it in items:
            parts = [safe(p) for p in it["path"]]
            rel = os.path.join(*parts) + SUFFIX.get(it["class"], ".luau")
            full = os.path.abspath(os.path.join(ROOT, rel))
            if not full.startswith(ROOT):
                continue
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w", encoding="utf-8", newline="\n") as f:
                f.write(it["source"])
            wrote += 1
        body = json.dumps({"wrote": wrote}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


os.makedirs(ROOT, exist_ok=True)
HTTPServer(("127.0.0.1", 8766), H).serve_forever()
