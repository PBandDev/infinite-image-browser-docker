"""Check the built frontend against the source version inside an IIB image."""

import json
import sys
from pathlib import Path

vue = Path(sys.argv[1])
config = json.loads((vue / "src-tauri/tauri.conf.json").read_text(encoding="utf-8"))
version = config["package"]["version"].strip()
if not version:
    sys.exit("verification failed: empty frontend version in tauri.conf.json")

# Minifiers can emit any of these delimiters. Match the entire literal.
markers = [f"version:{quote}{version}{quote}" for quote in ('"', "'", "`")]
assets = vue / "dist/assets"
files = list(assets.rglob("*.js"))
if not files:
    sys.exit(f"verification failed: no JavaScript assets under {assets}")

for path in files:
    bundle = path.read_text(encoding="utf-8")
    if any(marker in bundle for marker in markers):
        print(f"Verified frontend version {version} in {path.name}")
        break
else:
    sys.exit(f"verification failed: expected frontend version {version} in {len(files)} assets")
