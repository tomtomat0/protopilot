"""Unpacks what Distant Horizons packs: Zstandard, LZ4 and XZ. Only with what Python brings along: from 3.14 on Zstandard is part of it, for older ones it is
written out here (RFC 8878). That is about a hundred times slower, but the picture of the land still comes in seconds."""
import lzma
import struct

MOST = 24 * 1024 * 1024      # bytes: no part of the land is that big, a damaged file may say so


class Broken(ValueError):
    pass


# ------------------------------------------------------------------------------------------------ LZ4
def lz4_block(b, out=None, most=MOST):
    """One block; out = what came before (blocks may look back into it)"""
    out = bytearray() if out is None else out
    p, n = 0, len(b)
    try:
        while p < n:
            t = b[p]
            p += 1
            k = t >> 4
            if k == 15:
                while True:
                    v = b[p]
                    p += 1
                    k += v
                    if v != 255:
                        break
            if p + k > n:
                raise Broken("cut off")
            out += b[p:p + k]
            p += k
            if p == n:
                return out
            d = b[p] | b[p + 1] << 8
            p += 2
            k = t & 15
            if k == 15:
                while True:
                    v = b[p]
                    p += 1
                    k += v
                    if v != 255:
                        break
            copy(out, d, k + 4)
            if len(out) > most:
                raise Broken("too big")
    except IndexError:
        raise Broken("cut off")
    return out


def copy(out, d, k):
    """k bytes once more, from d bytes back"""
    n = len(out)
    if not 0 < d <= n:
        raise Broken("looks back too far")
    if d >= k:
        out += out[n - d:n - d + k]
    else:
        q = bytes(out[n - d:])
        out += (q * (k // d + 1))[:k]


def lz4(b):
    """The LZ4 frame format"""
    out, p = bytearray(), 0
    while p < len(b):
        if len(b) < p + 7:
            raise Broken("cut off")
        magic = struct.unpack_from("<I", b, p)[0]
        if 0x184D2A50 <= magic <= 0x184D2A5F:      # a frame to be skipped
            p += 8 + struct.unpack_from("<I", b, p + 4)[0]
            continue
        if magic != 0x184D2204:
            raise Broken("not LZ4")
        f = b[p + 4]
        p += 7 + (8 if f & 8 else 0) + (4 if f & 1 else 0)
        while True:
            if p + 4 > len(b):
                raise Broken("cut off")
            n = struct.unpack_from("<I", b, p)[0]
            p += 4
            if not n:
                break
            raw, n = n >> 31, n & 0x7FFFFFFF
            if p + n > len(b):
                raise Broken("cut off")
            if raw:
                out += b[p:p + n]
            else:
                lz4_block(b[p:p + n], out)
            p += n + (4 if f & 16 else 0)
        p += 4 if f & 4 else 0
    return bytes(out)


# ------------------------------------------------------------------------------------------------ Zstandard
def _bits(b):
    """The bits of a part that is read from its end: (number, how many bits)"""
    if not b or not b[-1]:
        raise Broken("damaged bits")
    return int.from_bytes(b, "little"), len(b) * 8 - 9 + b[-1].bit_length()


def _fse(b, p, most_log, most_sym):
    """A table of probabilities -> (table, its log, where it ends). table[state] = (symbol, bits, base)"""
    v = int.from_bytes(b[p:p + 140], "little")
    log = (v & 15) + 5
    if log > most_log:
        raise Broken("damaged table")
    at, left, P = 4, 1 << log, []
    while left > 0:
        if len(P) > most_sym:
            raise Broken("damaged table")
        n = (left + 1).bit_length()
        q = v >> at & (1 << n) - 1
        low = (1 << n - 1) - 1
        cut = (1 << n) - 1 - (left + 1)
        if q & low < cut:
            q &= low
            at += n - 1
        else:
            if q > low:
                q -= cut
            at += n
        q -= 1
        P.append(q)
        left -= abs(q)
        if q == 0:
            while True:
                r = v >> at & 3
                at += 2
                P += [0] * r
                if r < 3:
                    break
    if left or p + (at + 7) // 8 > len(b):
        raise Broken("damaged table")
    return _table(P, log), log, p + (at + 7) // 8


def _table(P, log):
    size = 1 << log
    T, high, n = [0] * size, size, {}
    for s, q in enumerate(P):
        if q == -1:
            high -= 1
            T[high] = s
            n[s] = 1
        elif q:
            n[s] = q
    step, i = (size >> 1) + (size >> 3) + 3, 0
    for s, q in enumerate(P):
        for _ in range(max(q, 0)):
            T[i] = s
            i = i + step & size - 1
            while i >= high:
                i = i + step & size - 1
    out = []
    for s in T:
        k = n[s]
        n[s] = k + 1
        b = log - (k.bit_length() - 1)
        out.append((s, b, (k << b) - size))
    return out


def _weights(b, p):
    """The code table for the letters -> (table, its number of bits, where it ends). table[bits] = (letter, bits used)"""
    h = b[p]
    p += 1
    if h >= 128:
        n = h - 127
        W = [b[p + i // 2] >> (0 if i & 1 else 4) & 15 for i in range(n)]
        p += (n + 1) // 2
    else:
        end = p + h
        T, log, q = _fse(b[:end], p, 6, 255)
        v, at = _bits(b[q:end])
        W, S = [], []
        for _ in range(2):
            at -= log
            S.append(v >> at & (1 << log) - 1 if at >= 0 else 0)
        if at < 0:
            raise Broken("damaged letters")
        i = 0
        while True:
            s, k, base = T[S[i]]
            W.append(s)
            at -= k
            if at < 0:
                W.append(T[S[1 - i]][0])
                break
            S[i] = base + (v >> at & (1 << k) - 1)
            i = 1 - i
            if len(W) > 255:
                raise Broken("damaged letters")
        p = end
    total = sum(1 << w - 1 for w in W if w)
    if not total:
        raise Broken("damaged letters")
    log = total.bit_length()
    rest = (1 << log) - total
    if rest & rest - 1 or log > 12:
        raise Broken("damaged letters")
    W.append(rest.bit_length())
    T = []
    for w in range(1, log + 1):
        for s, q in enumerate(W):
            if q == w:
                T += [(s, log + 1 - w)] * (1 << w - 1)
    return T, log, p


def _letters(b, H, n):
    """One stream of letters"""
    T, log = H
    v, at = _bits(b)
    out, mask = bytearray(n), (1 << log) - 1
    # (a big number is slow to shift: take it in pieces of about 64 letters)
    i = 0
    while i < n:
        lo = max(at - 960, 0)
        w, k = v >> lo & (1 << at - lo) - 1, at - lo
        if not lo:
            w <<= log
            k += log
        stop = log if not lo else log + 12
        while i < n and k >= stop:
            s, u = T[w >> k - log & mask]
            out[i] = s
            i += 1
            k -= u
        at = lo + k - (0 if lo else log)
        if at <= 0 and i < n:
            raise Broken("damaged letters")
    if at:
        raise Broken("damaged letters")
    return out


LL = [(i, 0) for i in range(16)] + [(16, 1), (18, 1), (20, 1), (22, 1), (24, 2), (28, 2), (32, 3), (40, 3), (48, 4), (64, 6), (128, 7), (256, 8), (512, 9), (1024, 10), (2048, 11), (4096, 12), (8192, 13), (16384, 14), (32768, 15), (65536, 16)]
ML = [(i + 3, 0) for i in range(32)] + [(35, 1), (37, 1), (39, 1), (41, 1), (43, 2), (47, 2), (51, 3), (59, 3), (67, 4), (83, 4), (99, 5), (131, 7), (259, 8), (515, 9), (1027, 10), (2051, 11), (4099, 12), (8195, 13), (16387, 14), (32771, 15), (65539, 16)]
OF = [(1 << i, i) for i in range(32)]
USUAL = ((_table([4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 1, -1, -1, -1, -1], 6), 6),
         (_table([1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1], 5), 5),
         (_table([1, 4, 3, 2, 2, 2, 2, 2, 2] + [1] * 37 + [-1] * 7, 6), 6))


def _block(b, out, mem, most):
    """One packed block"""
    h = b[0]
    kind, form = h & 3, h >> 2 & 3
    if kind < 2:      # letters as they are, or one letter many times
        n, p = (h >> 3, 1) if not form & 1 else ((h | b[1] << 8) >> 4, 2) if form == 1 else ((h | b[1] << 8 | b[2] << 16) >> 4, 3)
        if n > most:
            raise Broken("too big")
        lit = b[p:p + n] if kind == 0 else bytes(b[p:p + 1]) * n
        p += n if kind == 0 else 1
    else:
        w, p = ((10, 3), (10, 3), (14, 4), (18, 5))[form]
        v = int.from_bytes(b[:p], "little") >> 4
        n, k = v & (1 << w) - 1, v >> w & (1 << w) - 1
        end = p + k
        if end > len(b) or n > most:
            raise Broken("cut off")
        if kind == 2:
            T, log, p = _weights(b[:end], p)
            T += [T[-1]] * ((1 << log) - len(T))
            mem["h"] = (T, log)
        if not mem.get("h"):
            raise Broken("letters without a table")
        if form == 0:
            lit = _letters(b[p:end], mem["h"], n)
        else:
            a = struct.unpack_from("<3H", b, p)
            p += 6
            each, lit = (n + 3) // 4, bytearray()
            for i in range(4):
                q = p + a[i] if i < 3 else end
                lit += _letters(b[p:q], mem["h"], each if i < 3 else n - 3 * each)
                p = q
        p = end
    if len(lit) < n:
        raise Broken("cut off")
    n = b[p]
    p += 1
    if n >= 255:
        n = b[p] + (b[p + 1] << 8) + 0x7F00
        p += 2
    elif n >= 128:
        n = (n - 128 << 8) + b[p]
        p += 1
    if not n:
        out += lit
        return
    modes, T = b[p], []
    p += 1
    for i, (key, log, sym) in enumerate((("l", 9, 35), ("o", 8, 31), ("m", 9, 52))):
        m = modes >> 6 - 2 * i & 3
        if m == 0:
            mem[key] = USUAL[i]
        elif m == 1:
            mem[key] = ([(b[p], 0, 0)], 0)
            p += 1
        elif m == 2:
            t, g, p = _fse(b, p, log, sym)
            mem[key] = (t, g)
        elif key not in mem:
            raise Broken("a table is missing")
        T.append(mem[key])
    (TL, gl), (TO, go), (TM, gm) = T
    whole, at = _bits(b[p:])
    R, q = mem["r"], 0
    lo = max(at - 4096, 0)      # (again in pieces: shifting a small number is much quicker)
    v, at = whole >> lo, at - lo

    def more():
        nonlocal v, at, lo
        at += lo
        lo = max(at - 4096, 0)
        v = whole >> lo & (1 << at - lo) - 1
        at -= lo
    at -= gl
    sl = v >> at & (1 << gl) - 1
    at -= go
    so = v >> at & (1 << go) - 1
    at -= gm
    sm = v >> at & (1 << gm) - 1
    for i in range(n):
        if at < 160 and lo:
            more()
        cl, bl, nl = TL[sl]
        co, bo, no = TO[so]
        cm, bm, nm = TM[sm]
        at -= co
        if at < 0:
            raise Broken("cut off")
        d = (1 << co) + (v >> at & (1 << co) - 1)
        base, k = ML[cm]
        at -= k
        ml = base + (v >> at & (1 << k) - 1 if at >= 0 else 0)
        base, k = LL[cl]
        at -= k
        if at < 0:
            raise Broken("cut off")
        ll = base + (v >> at & (1 << k) - 1)
        if d > 3:
            d -= 3
            R[:] = [d, R[0], R[1]]
        else:
            d -= 0 if ll else -1
            if d == 1:
                d = R[0]
            elif d == 2:
                d = R[1]
                R[:2] = [d, R[0]]
            else:
                d = R[2] if d == 3 else R[0] - 1
                R[:] = [d, R[0], R[1]]
        if i < n - 1:
            at -= bl
            sl = nl + (v >> at & (1 << bl) - 1 if at >= 0 else 0)
            at -= bm
            sm = nm + (v >> at & (1 << bm) - 1 if at >= 0 else 0)
            at -= bo
            if at < 0:
                raise Broken("cut off")
            so = no + (v >> at & (1 << bo) - 1)
        if ll:
            out += lit[q:q + ll]
            q += ll
        copy(out, d, ml)
        if len(out) > most:
            raise Broken("too big")
    if at or lo:
        raise Broken("damaged")
    out += lit[q:]


def zstd_slow(b, most=MOST):
    """Zstandard without help"""
    out, p = bytearray(), 0
    try:
        while p < len(b):
            magic = struct.unpack_from("<I", b, p)[0]
            p += 4
            if 0x184D2A50 <= magic <= 0x184D2A5F:
                p += 4 + struct.unpack_from("<I", b, p)[0]
                continue
            if magic != 0xFD2FB528:
                raise Broken("not Zstandard")
            f = b[p]
            p += 1
            one = f >> 5 & 1
            if f & 3:
                raise Broken("needs a dictionary")
            p += 0 if one else 1
            p += (one, 2, 4, 8)[f >> 6]
            mem, part = {"r": [1, 4, 8]}, bytearray()
            while True:
                h = b[p] | b[p + 1] << 8 | b[p + 2] << 16
                p += 3
                last, kind, n = h & 1, h >> 1 & 3, h >> 3
                if kind == 1:
                    if len(part) + n > most:
                        raise Broken("too big")
                    part += b[p:p + 1] * n
                    p += 1
                elif kind == 3 or p + n > len(b):
                    raise Broken("cut off")
                else:
                    if kind == 0:
                        part += b[p:p + n]
                    else:
                        _block(b[p:p + n], part, mem, most)
                    p += n
                if last:
                    break
            p += 4 if f & 4 else 0
            out += part
    except (IndexError, struct.error, KeyError, ValueError) as e:
        raise e if isinstance(e, Broken) else Broken("damaged")
    return bytes(out)


def _quick():
    """The Zstandard of this Python, or of a package that happens to be there"""
    try:
        from compression import zstd as Z      # Python 3.14 and newer
        return Z.decompress, Z.ZstdError
    except ImportError:
        pass
    try:
        from backports import zstd as Z
        return Z.decompress, Z.ZstdError
    except ImportError:
        pass
    try:
        import zstandard as Z
        return lambda b: Z.ZstdDecompressor().decompressobj().decompress(b), Z.ZstdError
    except ImportError:
        return None, None


QUICK, QuickError = _quick()


def zstd(b):
    if not QUICK:
        return zstd_slow(b)
    try:
        return QUICK(b)
    except (QuickError, EOFError, MemoryError, ValueError) as e:
        raise Broken("damaged") from e


def xz(b):
    try:
        return lzma.decompress(b)
    except (lzma.LZMAError, EOFError, MemoryError) as e:
        raise Broken("damaged") from e


# the numbers Distant Horizons writes into CompressionMode
MODES = {0: bytes, 1: lz4, 2: zstd, 3: xz, 4: zstd}
