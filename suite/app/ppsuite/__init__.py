"""Protopilot Suite: the desktop program for setup and tuning. The engine (reading worlds, working out planes, tuning them) is importer/ppimport."""
import os
import sys
from pathlib import Path

VERSION = "3.5.10"
HERE = Path(__file__).resolve().parent
APP = HERE.parent


def _engine():
    """The folder that has ppimport in it: next to this program (download) or in the project"""
    for d in (os.environ.get("PROTOPILOT_ENGINE"), APP / "engine", APP.parent.parent / "importer"):
        if d and (Path(d) / "ppimport" / "__init__.py").is_file():
            return Path(d)
    raise SystemExit("A part of this program is missing (ppimport). Unpack the whole download again.")


ENGINE = _engine()
if str(ENGINE) not in sys.path:
    sys.path.insert(0, str(ENGINE))


def suite_dir(name):
    """suite/parts or suite/hover: next to this program (download) or in the project; None = not there"""
    for d in (os.environ.get("PROTOPILOT_" + name.upper()), APP / name, APP.parent / name):
        if d and Path(d).is_dir():
            return Path(d)
    return None
