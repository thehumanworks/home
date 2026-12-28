"""Move Home Manager's tny input to the latest release before an online rebuild."""

import json
import re
import subprocess
import sys
from http.client import HTTPException
from pathlib import Path
from urllib.request import urlopen

LATEST = "https://api.github.com/repos/thehumanworks/tny/releases/latest"
INPUT = re.compile(
    r'(inputs\.tny\.url = "github:thehumanworks/tny/v)([0-9]+\.[0-9]+\.[0-9]+)(";)'
)


def update(flake):
    original = flake.read_text()
    pins = INPUT.findall(original)
    if len(pins) != 1:
        raise ValueError("expected one tny release tag in flake.nix")
    current = pins[0][1]

    with urlopen(LATEST, timeout=8) as response:
        release = json.loads(response.read())
    match = re.fullmatch(r"v([0-9]+\.[0-9]+\.[0-9]+)", release["tag_name"])
    if not match or release["draft"] or release["prerelease"]:
        raise ValueError("expected a stable tny release")
    version = match[1]
    if tuple(map(int, version.split("."))) <= tuple(map(int, current.split("."))):
        return

    print(f"rebuild: fetching tny {version}", file=sys.stderr)
    updated = INPUT.sub(rf"\g<1>{version}\g<3>", original)
    flake.write_text(updated)
    try:
        subprocess.run(
            ["nix", "flake", "update", "tny", "--flake", str(flake.parent)], check=True
        )
    except BaseException:
        # Nix writes flake.lock only on success, so flake.nix must match the old lock.
        if flake.read_text() == updated:
            flake.write_text(original)
        raise
    print(f"rebuild: tny {current} -> {version}", file=sys.stderr)


if __name__ == "__main__":
    try:
        update(Path(sys.argv[1]))
    except (
        OSError,
        HTTPException,
        ValueError,
        KeyError,
        TypeError,
        subprocess.CalledProcessError,
    ) as error:
        sys.exit(f"tny update: {error}")
