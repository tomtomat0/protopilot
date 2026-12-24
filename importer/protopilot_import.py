#!/usr/bin/env python3
"""Protopilot Import. Start it without anything: a page opens in your browser.
  python3 protopilot_import.py list PATH                            what is in a world, a folder or a schematic
  python3 protopilot_import.py import PATH --id ID --out FOLDER     analyse, tune and save"""
import sys

if sys.version_info < (3, 9):
    sys.exit("Protopilot Import needs Python 3.9 or newer. This is Python %d.%d. Get a new one from python.org." % sys.version_info[:2])
sys.dont_write_bytecode = True
from ppimport.app_cli import main  # noqa: E402

if __name__ == "__main__":
    sys.exit(main())
