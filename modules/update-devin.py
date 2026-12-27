"""Refresh Home Manager's Devin CLI pin before an online rebuild."""

import base64
import json
import re
import subprocess
import sys
from http.client import HTTPException
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.request import urlopen

BASE = "https://static.devin.ai/cli"


def update(path, system):
    original = path.read_bytes()
    pin = json.loads(original)
    with urlopen(f"{BASE}/current/manifest.json", timeout=8) as response:
        release = json.loads(response.read())

    version = release["version"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("expected a stable Devin release")
    current = pin["version"]
    if tuple(map(int, version.split("."))) <= tuple(map(int, current.split("."))):
        return

    # Validate every platform before changing the shared pin.
    urls = {}
    for name, target in pin["targets"].items():
        asset = release["platforms"][target["target"]]
        # devin.nix builds this URL itself, so the manifest must agree with it.
        urls[name] = f"{BASE}/{version}/devin-{version}-{target['target']}.tar.gz"
        if asset["url"] != urls[name]:
            raise ValueError(f"unexpected download URL for {name}")
        if not re.fullmatch(r"[0-9a-f]{64}", asset["sha256"]):
            raise ValueError(f"missing SHA-256 for {name}")
        digest = bytes.fromhex(asset["sha256"])
        target["hash"] = "sha256-" + base64.b64encode(digest).decode()

    # Nix verifies the local archive and reuses it for pkgs.fetchurl.
    print(f"rebuild: fetching Devin {version}", file=sys.stderr)
    subprocess.run(
        [
            "nix",
            "store",
            "prefetch-file",
            "--json",
            "--expected-hash",
            pin["targets"][system]["hash"],
            urls[system],
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )

    pin["version"] = version
    # Replace the whole file atomically, leaving edits made during the download alone.
    with TemporaryDirectory(dir=path.parent) as tmp:
        candidate = Path(tmp) / path.name
        candidate.write_text(json.dumps(pin, indent=2) + "\n")
        if path.is_symlink() or path.read_bytes() != original:
            raise ValueError("release file changed during update")
        candidate.chmod(path.stat().st_mode)
        candidate.replace(path)
    print(f"rebuild: Devin {current} -> {version}", file=sys.stderr)


if __name__ == "__main__":
    try:
        update(Path(sys.argv[1]), sys.argv[2])
    except (
        OSError,
        HTTPException,
        ValueError,
        KeyError,
        TypeError,
        subprocess.CalledProcessError,
    ) as error:
        sys.exit(f"Devin update: {error}")
