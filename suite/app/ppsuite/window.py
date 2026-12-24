"""The page in a window of its own, without tabs and address bar. What draws it is a browser that is on the computer anyway (Windows always has
Edge), with a profile of its own: it is a program of its own in the task bar, no extension or account of the player is in it, and closing it ends Protopilot."""
import os
import shutil
import subprocess
import sys
from pathlib import Path

from . import store

NT, MAC = os.name == "nt", sys.platform == "darwin"
SIZE = (1360, 860)
CHROMIUM = ["chromium", "chromium-browser", "google-chrome-stable", "google-chrome", "microsoft-edge-stable", "microsoft-edge", "brave-browser", "brave", "vivaldi-stable", "vivaldi", "ungoogled-chromium", "thorium-browser", "opera"]
FLATPAK = ["org.chromium.Chromium", "com.google.Chrome", "com.microsoft.Edge", "com.brave.Browser", "io.github.ungoogled_software.ungoogled_chromium", "com.vivaldi.Vivaldi", "org.mozilla.firefox"]
# Firefox has no app windows: in its own profile everything but the page is taken away
USER_JS = "".join('user_pref("%s", %s);\n' % q for q in [
    ("toolkit.legacyUserProfileCustomizations.stylesheets", "true"), ("browser.shell.checkDefaultBrowser", "false"), ("browser.aboutwelcome.enabled", "false"), ("browser.startup.homepage_override.mstone", '"ignore"'),
    ("datareporting.policy.dataSubmissionEnabled", "false"), ("toolkit.telemetry.reportingpolicy.firstRun", "false"), ("trailhead.firstrun.didSeeAboutWelcome", "true"), ("browser.tabs.inTitlebar", "0"), ("browser.tabs.warnOnClose", "false"),
    ("browser.sessionstore.resume_from_crash", "false"), ("browser.startup.page", "0"), ("browser.download.alwaysOpenPanel", "false"), ("termsofuse.bypassNotification", "true"), ("browser.preonboarding.enabled", "false"), ("sidebar.revamp", "false"), ("signon.rememberSignons", "false"), ("browser.cache.disk.enable", "false"),
    ("browser.safebrowsing.malware.enabled", "false"), ("browser.safebrowsing.phishing.enabled", "false"), ("browser.safebrowsing.downloads.enabled", "false"), ("media.gmp-manager.updateEnabled", "false"), ("app.normandy.enabled", "false"), ("extensions.systemAddon.update.enabled", "false")])
USER_CSS = "#navigator-toolbox, #TabsToolbar, #nav-bar, #PersonalToolbar, #sidebar-main, #sidebar-launcher-splitter { visibility: collapse !important; min-height: 0 !important; max-height: 0 !important; border: 0 !important; }\n"


def found():
    """[(kind, command, place for its profile)], the best first"""
    data, home, out = store.home(), Path.home(), []
    if NT:
        for t, kind in ((r"Microsoft\Edge\Application\msedge.exe", "chromium"), (r"Google\Chrome\Application\chrome.exe", "chromium"), (r"BraveSoftware\Brave-Browser\Application\brave.exe", "chromium"), (r"Vivaldi\Application\vivaldi.exe", "chromium"), (r"Mozilla Firefox\firefox.exe", "firefox")):
            for v in ("ProgramFiles(x86)", "ProgramFiles", "ProgramW6432", "LOCALAPPDATA"):
                p = os.environ.get(v) and os.path.join(os.environ[v], t)
                if p and os.path.isfile(p) and not any(c == [p] for _, c, _ in out):
                    out.append((kind, [p], data))
        return out
    if MAC:
        return [("firefox" if n == "Firefox" else "chromium", ["/Applications/%s.app/Contents/MacOS/%s" % (n, m)], data) for n, m in (("Google Chrome", "Google Chrome"), ("Microsoft Edge", "Microsoft Edge"), ("Brave Browser", "Brave Browser"), ("Chromium", "Chromium"), ("Firefox", "firefox"))
                if os.path.isfile("/Applications/%s.app/Contents/MacOS/%s" % (n, m))]
    fox = []
    for n in CHROMIUM + ["firefox", "firefox-esr", "librewolf"]:
        p = shutil.which(n)
        if p:      # (a snap may only write into its own folder)
            snap = "/snap/" in p or "/snap/" in os.path.realpath(p) or os.path.realpath(p).endswith("/snap")
            (out if n in CHROMIUM else fox).append(("chromium" if n in CHROMIUM else "firefox", [p], home / "snap" / n / "common" if snap else data))
    pak = shutil.which("flatpak")
    for i in FLATPAK if pak else []:
        if any((d / "app" / i).is_dir() for d in (Path("/var/lib/flatpak"), home / ".local/share/flatpak")):
            (fox if "firefox" in i else out).append(("firefox" if "firefox" in i else "chromium", [pak, "run", i], home / ".var/app" / i / "data"))
    return out + fox


def lock(folder):
    """A profile serves one window. Started twice, the second Protopilot takes the next one -> its folder and the open lock (free again when the program ends, however it ends)"""
    for n in range(1, 10):
        d = Path(folder) / ("protopilot-window" + (str(n) if n > 1 else ""))
        try:
            d.mkdir(parents=True, exist_ok=True)
            f = open(d / "in-use", "a+b")
            f.seek(0)
        except OSError:
            continue
        try:
            if NT:
                import msvcrt
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return d, f
        except OSError:
            f.close()
    return None, None


def command(kind, start, url, d):
    if kind == "firefox":
        (d / "chrome").mkdir(exist_ok=True)
        (d / "user.js").write_text(USER_JS, encoding="utf-8")
        (d / "chrome" / "userChrome.css").write_text(USER_CSS, encoding="utf-8")
        return start + ["--no-remote", "--profile", str(d), "--name", "Protopilot", "--class", "Protopilot", "--width", str(SIZE[0]), "--height", str(SIZE[1]), "--new-window", url]
    return start + ["--app=" + url, "--user-data-dir=" + str(d), "--window-size=%d,%d" % SIZE, "--class=Protopilot", "--no-first-run", "--no-default-browser-check", "--disable-background-mode", "--disable-background-networking", "--disable-sync",
                    "--disable-extensions", "--disable-component-update", "--disable-features=Translate,msEdgeSidebarV2,msHubApps", "--hide-crash-restore-bubble", "--disk-cache-size=20000000"]


class Window:
    """open() -> True when there is a window; wait() comes back when it was closed; close() closes it"""
    def __init__(self):
        self.p = self.held = None

    def open(self, url):
        more = os.environ.get("PROTOPILOT_WINDOW_FLAGS", "").split()      # for tests
        for kind, start, place in found():
            d, held = lock(place)
            if not d:
                continue
            try:
                p = subprocess.Popen(command(kind, start, url, d) + more, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=not NT)
                try:
                    p.wait(2.5)      # ended at once: it could not start here (no screen, a broken installation). The next one, please
                    held.close()
                    continue
                except subprocess.TimeoutExpired:
                    self.p, self.held = p, held
                    return True
            except OSError:
                held.close()
        return False

    def wait(self):
        self.p.wait()

    def close(self):
        if self.p and self.p.poll() is None:
            try:
                self.p.terminate()
                self.p.wait(5)
            except (OSError, subprocess.TimeoutExpired):
                pass
        if self.held:
            self.held.close()
            self.held = None
