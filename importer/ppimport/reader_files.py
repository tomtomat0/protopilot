"""Folders, files and zips behind one set of functions, for reading only. A path inside a zip is written "x.zip!/folder/file"."""
import os
import time
import zipfile

MAX_FILE = 512 << 20


class ReadError(Exception):
    """Something could not be read. The text is meant for the player."""


_zips = {}


def _split(path):
    path = os.fspath(path)
    i = path.lower().find(".zip!/")
    if i >= 0:
        return path[:i + 4], path[i + 6:].strip("/")
    if path.lower().endswith(".zip!"):
        return path[:-1], ""
    if path.lower().endswith(".zip") and os.path.isfile(path):
        return path, ""
    return path, None


def _zip(path):
    st = os.stat(path)
    key = (path, st.st_size, st.st_mtime)
    z = _zips.get(path)
    if not z or z[0] != key:
        dirs, files = {"": set()}, {}
        with zipfile.ZipFile(path) as f:
            for e in f.infolist():
                parts = [p for p in e.filename.replace("\\", "/").split("/") if p]
                if e.is_dir() or not parts or ".." in parts:
                    continue
                files["/".join(parts)] = e
                for i in range(len(parts)):
                    d = "/".join(parts[:i])
                    dirs.setdefault(d, set()).add(parts[i])
        _zips.clear()
        _zips[path] = z = (key, dirs, files)
    return z


def join(path, *names):
    f, inner = _split(path)
    if inner is None:
        return os.path.join(path, *names)
    return f + "!/" + "/".join([p for p in (inner,) + names if p])


def base(path):
    return os.path.basename(path.rstrip("/\\")).replace(".zip!", ".zip")


def parent(path):
    return path[:path.rindex("/")] if ".zip!/" in path.lower() else os.path.dirname(path)


def isdir(path):
    f, inner = _split(path)
    if inner is None:
        return os.path.isdir(f)
    try:
        return inner in _zip(f)[1]
    except (OSError, zipfile.BadZipFile):
        return False


def isfile(path):
    f, inner = _split(path)
    if inner is None:
        return os.path.isfile(f)
    try:
        return inner in _zip(f)[2]
    except (OSError, zipfile.BadZipFile):
        return False


def names(path):
    """Names in a folder, sorted; [] when there is no such folder or it may not be read."""
    f, inner = _split(path)
    try:
        return sorted(os.listdir(f) if inner is None else _zip(f)[1].get(inner, ()))
    except (OSError, zipfile.BadZipFile):
        return []


def size(path):
    f, inner = _split(path)
    return os.path.getsize(f) if inner is None else _zip(f)[2][inner].file_size


def mtime(path):
    try:
        return os.path.getmtime(_split(path)[0])
    except OSError:
        return None


def _read(path, limit):
    f, inner = _split(path)
    if inner is None:
        if not limit and os.path.getsize(f) > MAX_FILE:
            raise ReadError("The file is larger than %d MB: too large." % (MAX_FILE >> 20))
        with open(f, "rb") as h:
            return h.read(limit) if limit else h.read()
    files = _zip(f)[2]
    if inner not in files:
        raise ReadError("There is no %s in %s." % (inner, f))
    if files[inner].file_size > MAX_FILE:
        raise ReadError("The file is larger than %d MB: too large." % (MAX_FILE >> 20))
    with zipfile.ZipFile(f) as z, z.open(files[inner]) as h:
        return h.read(limit) if limit else h.read()


def _stamp(path):
    try:
        st = os.stat(_split(path)[0])
        return st.st_size, st.st_mtime_ns
    except OSError:
        return None


def read(path, limit=None):
    """The bytes of a file. Read once more when the file changed during reading: the game may be saving."""
    for again in (True, False):
        a = _stamp(path)
        data = _read(path, limit)
        if a == _stamp(path) or not again:
            return data
        time.sleep(0.2)


def retry(fn, *args):
    """fn(*args), and once more a moment later if it fails: a file the game is just writing is whole again soon."""
    try:
        return fn(*args)
    except Exception:
        time.sleep(0.25)
        return fn(*args)
