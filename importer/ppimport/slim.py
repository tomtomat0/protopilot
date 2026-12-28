"""Makes a Lua program smaller for the small disk of a ComputerCraft computer: comments, indentation, spaces at the ends of lines and
around operators and brackets go. Every line keeps its number, so an error message still points to the right line, and the program does exactly the same."""
import re

_LONG = re.compile(rb"\[(=*)\[")
_KEEP = re.compile(rb"^\s*--\s*KEEP:")       # a comment that has to stay (another program looks for it)

_WORD = frozenset(bytes([k]) for k in b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
_DOT = frozenset(bytes([k]) for k in b"0123456789.")


def slim(src):
    """bytes -> bytes"""
    out, i, n, line_start = [], 0, len(src), True
    while i < n:
        c = src[i:i + 1]
        if line_start:
            j = i
            while src[j:j + 1] in (b" ", b"\t") and j < n:
                j += 1
            if _KEEP.match(src[i:src.find(b"\n", i) if src.find(b"\n", i) >= 0 else n]):
                e = src.find(b"\n", i)
                e = n if e < 0 else e
                out.append(src[j:e])
                i = e
                line_start = False
                continue
            i, line_start = j, False
            continue
        if c == b"\n":
            while out and out[-1] in (b" ", b"\t", b"\r"):
                out.pop()
            out.append(c)
            line_start = True
            i += 1
        elif c in (b" ", b"\t"):
            j = i
            while j < n and src[j:j + 1] in (b" ", b"\t"):
                j += 1
            a, b = out[-1][-1:] if out else b"\n", src[j:j + 1]
            if (a in _WORD and b in _WORD) or a == b"-" == b or (a == b"." and b in _DOT) or (b == b"." and a in _DOT) or (a == b"[" and b in (b"[", b"=")):
                out.append(b" ")      # two words, "- -", a number or more dots beside "..": they need it
            i = j
        elif c in (b'"', b"'"):
            j = i + 1
            while j < n and src[j:j + 1] != c:
                j += 2 if src[j:j + 1] == b"\\" else 1
            out.append(src[i:j + 1])
            i = j + 1
        elif c == b"[" and _LONG.match(src, i):
            e = _end(src, i)
            out.append(src[i:e])
            i = e
        elif c == b"-" and src[i:i + 2] == b"--":
            if _LONG.match(src, i + 2):
                e = _end(src, i + 2)
                gone = src[i:e].count(b"\n")
                out.append(b"\n" * gone if gone else b" ")      # a comment between two words still separates them
                i = e
            else:
                e = src.find(b"\n", i)
                i = n if e < 0 else e
        else:
            out.append(c)
            i += 1
    while out and out[-1] in (b" ", b"\t", b"\r"):
        out.pop()
    return b"".join(out)


def _end(src, i):
    m = _LONG.match(src, i)
    e = src.find(b"]" + m.group(1) + b"]", m.end())
    if e < 0:
        raise ValueError("a long text or comment has no end")
    return e + len(m.group(1)) + 2
