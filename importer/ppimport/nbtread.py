"""Reading Minecraft's NBT data and the containers it is stored in. Standard library only. Nothing here ever writes a file.

parse(data, skip=..., stream=...) -> root compound as plain Python data (dict, list, int, float, str; byte arrays stay bytes)
unpack(data)                      -> uncompressed bytes, whatever the compression (gzip, zlib, LZ4 of Minecraft, none)
plain(value)                      -> the same value in a form json.dump can write"""
import math
import struct
import zlib

MAX_RAW = 1 << 30           # a file that grows past 1 GB when uncompressed is refused instead of filling the memory


class NbtError(ValueError):
    pass


_h, _H, _i, _q, _f, _d = (struct.Struct(">" + c) for c in "hHiqfd")
_SIZE = {1: 1, 2: 2, 3: 4, 4: 8, 5: 4, 6: 8}


def _text(raw):
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:          # Java writes emoji and the zero character in its own way
        s = raw.replace(b"\xc0\x80", b"\0").decode("utf-8", "surrogatepass" if b"\xed" in raw else "replace") if _ok(raw) else raw.decode("utf-8", "replace")
        return s.encode("utf-16", "surrogatepass").decode("utf-16", "replace")


def _ok(raw):
    try:
        raw.replace(b"\xc0\x80", b"\0").decode("utf-8", "surrogatepass")
        return True
    except UnicodeDecodeError:
        return False


class _Reader:
    """One pass over a byte string. skip: names whose content is jumped over. stream: {name: function(reader, count)} for
    lists of compounds that are too big to be held as dicts; the function has to read exactly count compounds."""

    def __init__(self, data, skip=(), stream=None):
        self.b, self.p, self.skip, self.stream = data, 0, frozenset(skip), stream or {}

    def string(self):
        b, p = self.b, self.p
        n = _H.unpack_from(b, p)[0]
        self.p = p + 2 + n
        if self.p > len(b):
            raise NbtError("the file ends in the middle of a text")
        return _text(b[p + 2:p + 2 + n])

    def count(self, size):
        n = _i.unpack_from(self.b, self.p)[0]
        self.p += 4
        if n < 0:
            n = 0
        if self.p + n * size > len(self.b):
            raise NbtError("the file ends in the middle of a list")
        return n

    def value(self, t):
        b, p = self.b, self.p
        if t == 10:
            return self.compound()
        if t == 3:
            self.p = p + 4
            return _i.unpack_from(b, p)[0]
        if t == 8:
            return self.string()
        if t == 1:
            self.p = p + 1
            return b[p] - 256 if b[p] > 127 else b[p]
        if t == 9:
            et = b[p]
            self.p = p + 1
            n = self.count(_SIZE.get(et, 1) if et else 0)
            if et == 0:
                return []
            if et in (3, 4, 5, 6):
                return self._array("iqfd"[et - 3], n)
            v = self.value
            return [v(et) for _ in range(n)]
        if t == 6:
            self.p = p + 8
            return _d.unpack_from(b, p)[0]
        if t == 5:
            self.p = p + 4
            return _f.unpack_from(b, p)[0]
        if t == 4:
            self.p = p + 8
            return _q.unpack_from(b, p)[0]
        if t == 2:
            self.p = p + 2
            return _h.unpack_from(b, p)[0]
        if t == 7:
            n = self.count(1)
            self.p += n
            return bytes(b[self.p - n:self.p])
        if t == 11:
            return self._array("i", self.count(4))
        if t == 12:
            return self._array("q", self.count(8))
        raise NbtError("unknown kind of data (%d): not an NBT file, or damaged" % t)

    def _array(self, c, n):
        r = struct.unpack_from(">%d%s" % (n, c), self.b, self.p)
        self.p += n * struct.calcsize(">" + c)
        return list(r)

    def compound(self):
        out, b = {}, self.b
        while True:
            t = b[self.p]
            self.p += 1
            if t == 0:
                return out
            k = self.string()
            if k in self.skip:
                self.jump(t)
            elif t == 9 and k in self.stream and b[self.p] in (0, 10):
                self.p += 1
                out[k] = self.stream[k](self, self.count(1))
            else:
                out[k] = self.value(t)

    def jump(self, t):
        """Go past a value without building it."""
        b = self.b
        s = _SIZE.get(t)
        if s:
            self.p += s
        elif t == 8:
            self.p += 2 + _H.unpack_from(b, self.p)[0]
        elif t in (7, 11, 12):
            s = {7: 1, 11: 4, 12: 8}[t]
            n = self.count(s)            # moves self.p itself, so not inside +=
            self.p += n * s
        elif t == 9:
            et = b[self.p]
            self.p += 1
            s = _SIZE.get(et)
            n = self.count(s or (1 if et else 0))
            if s:
                self.p += n * s
            elif et:
                for _ in range(n):
                    self.jump(et)
        elif t == 10:
            while True:
                k = b[self.p]
                self.p += 1
                if k == 0:
                    return
                self.p += 2 + _H.unpack_from(b, self.p)[0]
                self.jump(k)
        else:
            raise NbtError("unknown kind of data (%d): not an NBT file, or damaged" % t)


def parse(data, skip=(), stream=None):
    r = _Reader(data, skip, stream)
    try:
        if not data or data[0] != 10:
            raise NbtError("not an NBT file")
        r.p = 1
        r.string()
        return r.compound()
    except (struct.error, IndexError):
        raise NbtError("the file is cut off or damaged") from None
    except RecursionError:
        raise NbtError("the data is nested too deeply") from None


def _inflate(data, wbits):
    d = zlib.decompressobj(wbits)
    try:
        out = d.decompress(data, MAX_RAW)
    except zlib.error as e:
        raise NbtError("the compressed data is damaged (%s)" % e) from None
    if d.unconsumed_tail:
        raise NbtError("more than %d MB when uncompressed: too large" % (MAX_RAW >> 20))
    if not d.eof:
        raise NbtError("the compressed data is cut off")
    return out


def _lz4_block(src, size):
    out, i, n = bytearray(), 0, len(src)
    while i < n:
        tok = src[i]
        i += 1
        ln = tok >> 4
        if ln == 15:
            while True:
                c = src[i]
                i += 1
                ln += c
                if c != 255:
                    break
        out += src[i:i + ln]
        i += ln
        if i >= n:
            break
        off = src[i] | src[i + 1] << 8
        i += 2
        if not 0 < off <= len(out):
            raise NbtError("the compressed data is damaged (LZ4)")
        ln = (tok & 15) + 4
        if ln == 19:
            while True:
                c = src[i]
                i += 1
                ln += c
                if c != 255:
                    break
        s = len(out) - off
        while ln > 0:
            part = out[s:s + min(ln, off)]
            out += part
            ln -= len(part)
        if len(out) > size:
            raise NbtError("the compressed data is damaged (LZ4)")
    return bytes(out)


def _lz4(data):                      # the stream form of lz4-java ("LZ4Block"), which Minecraft uses for region files
    out, p = [], 0
    try:
        while p < len(data):
            if data[p:p + 8] != b"LZ4Block":
                raise NbtError("the compressed data is damaged (LZ4)")
            kind = data[p + 8] & 0xF0
            clen, rlen = struct.unpack_from("<ii", data, p + 9)
            p += 21
            if rlen == 0:
                break
            if not (0 <= clen <= len(data) - p and 0 < rlen <= 1 << 26):
                raise NbtError("the compressed data is damaged (LZ4)")
            part = data[p:p + clen]
            out.append(bytes(part) if kind == 0x10 else _lz4_block(part, rlen))
            p += clen
    except (IndexError, struct.error):
        raise NbtError("the compressed data is cut off") from None
    return b"".join(out)


def unpack(data):
    if data[:2] == b"\x1f\x8b":
        return _inflate(data, 31)
    if data[:8] == b"LZ4Block":
        return _lz4(data)
    if data[:1] == b"\x78" and len(data) > 1 and (data[0] << 8 | data[1]) % 31 == 0:
        return _inflate(data, 15)
    return bytes(data)


def plain(v):
    """The same data as json can write it: byte arrays become lists of numbers, impossible numbers (NaN) become None."""
    if isinstance(v, dict):
        return {k: plain(x) for k, x in v.items()}
    if isinstance(v, list):
        return [plain(x) for x in v]
    if isinstance(v, (bytes, bytearray)):
        return [x - 256 if x > 127 else x for x in v]
    if isinstance(v, float) and not math.isfinite(v):
        return None
    return v
