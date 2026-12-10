"""Read an API key from my .Renviron.txt file. This is the same as .Renviron file used by R.

File: $R_ENVIRON_USER if set, otherwise $OneDriveCommercial/dotfiles/.Renviron.txt.
Lines look like:  EVDS_KEY = "..."   (comments start with #).
The key is never written to a file or printed.
"""
import os
from pathlib import Path


def get_key(name):
    path = os.environ.get("R_ENVIRON_USER") or str(
        Path(os.environ["OneDriveCommercial"]) / "dotfiles" / ".Renviron.txt")
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        key, sep, value = line.partition("=")
        if sep and not line.lstrip().startswith("#") and key.strip() == name:
            return value.strip().strip('"').strip("'")
    raise KeyError(f"{name} not found in {path}")
