"""Collect native license texts after Cargo and mimalloc have built."""

import json
from pathlib import Path
import subprocess
import sys


def notices(cargo, mimalloc):
    if mimalloc:
        # The plugin extracts one versioned source directory next to its build.
        (license_file,) = Path(mimalloc).glob("mimalloc-*/LICENSE")
        yield license_file.parent.name
        yield license_file.read_text(encoding="utf-8")

    metadata = subprocess.check_output(
        [cargo, "metadata", "--locked", "--offline", "--format-version", "1"]
    )
    for package in json.loads(metadata)["packages"]:
        if package["source"] is None:  # Local waveform library
            continue
        name, version = package["name"], package["version"]
        yield f"{name} {version} ({package['license']})"
        yield f"https://crates.io/crates/{name}/{version}"
        source = Path(package["manifest_path"]).parent
        files = sorted(path for path in source.glob("LICENSE*") if path.is_file())
        if not files:
            raise RuntimeError(f"Review license files for {name} {version}")
        for path in files:
            yield path.read_text(encoding="utf-8")


if __name__ == "__main__":
    cargo, output, mimalloc = sys.argv[1:]
    Path(output).write_text("\n\n".join(notices(cargo, mimalloc)), encoding="utf-8")
