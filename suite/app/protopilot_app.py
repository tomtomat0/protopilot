#!/usr/bin/env python3
"""Protopilot: set up, check and tune an autopilot for your aircraft. Start it without anything: its window opens.
  --no-browser   open nothing, only say the address      --port N   use this port      --tab   open it as a tab of your browser"""
import os
import sys

if sys.version_info < (3, 9):
    sys.exit("Protopilot needs Python 3.9 or newer. This is Python %d.%d. Get a new one from python.org." % sys.version_info[:2])
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

if __name__ == "__main__":
    import argparse
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--no-browser", action="store_true")
    p.add_argument("--port", type=int, default=0)
    p.add_argument("--tab", action="store_true")
    a = p.parse_args()
    if a.tab:
        os.environ["PROTOPILOT_TAB"] = "1"
    from ppsuite import server
    try:
        sys.exit(server.serve(not a.no_browser, a.port))
    except Exception as e:      # started by a double click nobody would see it
        import traceback
        server.tell("Protopilot stopped: %s\n\n%s" % (e, traceback.format_exc()[-1500:]))
        sys.exit(1)
