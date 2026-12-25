#!/usr/bin/env python3
"""Checks pp_voice.dat: python3 suite/voice/check.py [folder for pictures and wav files]
 1. the build gives the same file again   2. every clip decoded and compared with the sound it was made from   3. loudness, clipping, clicks
 4. the decoder of pp_voice.lua gives the same samples as the one here   5. told apart by a small word recogniser that learnt from OTHER voices
 6. pictures (spectrograms: above the original, below what the player hears) and wav files to listen to"""
import sys, os, subprocess, tempfile, wave, numpy as np
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H); import codec, build
OUT = sys.argv[1] if len(sys.argv) > 1 else None; R = 48000; DAT = os.path.join(H, '../../src/pp_voice.dat'); LUA = os.path.join(H, '../../src/pp_voice.lua'); bad = []
def game(x):      # the game sends every sound to the players as DFPWM (cc.audio.dfpwm: encoder, then decoder with its low-pass)
    q = lq = fq = lb = 0; s = 0; out = np.empty(len(x), int)
    for i, v in enumerate(x):
        b = 1 if v > q or v == q == 127 else 0; t = 127 if b else -128; n = q + ((s * (t - q) + 512) >> 10)
        if n == q and n != t: n += 1 if b else -1
        if s != (1023 if b == lb else 0): s += 1 if b == lb else -1
        s = max(s, 8); a = (n + lq + 1) >> 1 if b != lb else n; lq = q = n; lb = b; fq += ((a - fq) * 140 + 128) >> 8; out[i] = fq
    return out
def rs(x, a, b): n = int(len(x) * b / a); X = np.fft.rfft(x); m = n // 2 + 1; Y = np.zeros(m, complex); k = min(m, len(X)); Y[:k] = X[:k]; return np.fft.irfft(Y, n) * n / len(x)
def stoi(x, y):      # how well speech is understood (Taal 2011): 1 = like the original, above 0.8 = nearly every word
    x, y = rs(x, R, 10000), rs(y, R, 10000); n = min(len(x), len(y)); x, y = np.pad(x[:n], 2000), np.pad(y[:n], 2000); w = np.hanning(258)[1:-1]
    f = lambda z: np.array([np.fft.rfft(w * z[i:i + 256], 512) for i in range(0, len(z) - 256, 128)]); X, Y = f(x), f(y); e = 20 * np.log10(np.linalg.norm(X, axis=1) + 1e-9); k = e > e.max() - 40
    fr = np.arange(257) * 10000 / 512; cf = 150 * 2 ** (np.arange(15) / 3); A = np.array([(fr >= c * 2 ** (-1 / 6)) & (fr < c * 2 ** (1 / 6)) for c in cf]).astype(float)
    X, Y = np.sqrt(np.abs(X[k]) ** 2 @ A.T).T, np.sqrt(np.abs(Y[k]) ** 2 @ A.T).T; N = min(30, X.shape[1]); d = []
    for m in range(N, X.shape[1] + 1):
        a, b = X[:, m - N:m], Y[:, m - N:m]; al = np.linalg.norm(a, axis=1, keepdims=True) / (np.linalg.norm(b, axis=1, keepdims=True) + 1e-9); b = np.minimum(b * al, a * (1 + 10 ** 0.75))
        a = a - a.mean(1, keepdims=True); b = b - b.mean(1, keepdims=True); d.append(((a * b).sum(1) / (np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1) + 1e-9)).mean())
    return float(np.mean(d))
def mfcc(x):
    x = rs(np.asarray(x, float), R, 16000); x = np.pad(x, 200); w = np.hanning(400); S = np.array([np.abs(np.fft.rfft(w * x[i:i + 400], 512)) ** 2 for i in range(0, len(x) - 400, 160)])
    m = lambda f: 2595 * np.log10(1 + f / 700); c = 700 * (10 ** (np.linspace(m(100), m(6000), 26) / 2595) - 1); f = np.arange(257) * 16000 / 512
    B = np.array([np.clip(np.minimum((f - c[i]) / (c[i + 1] - c[i]), (c[i + 2] - f) / (c[i + 2] - c[i + 1])), 0, None) for i in range(24)]); L = np.log(S @ B.T + S.max() * 1e-5)
    D = np.cos(np.pi / 24 * np.outer(np.arange(1, 13), np.arange(24) + 0.5)); M = L @ D.T; M = M - M.mean(0); d = np.gradient(M, axis=0) if len(M) > 2 else M * 0; return np.hstack((M, 2 * d))
def dtw(a, b):
    c = np.sqrt(((a[:, None] - b[None]) ** 2).sum(2)); D = np.full((len(a) + 1, len(b) + 1), 1e9); D[0, 0] = 0
    for i in range(len(a)):
        for j in range(len(b)): D[i + 1, j + 1] = c[i, j] + min(D[i, j], D[i, j + 1], D[i + 1, j])
    return D[-1, -1] / (len(a) + len(b))
def test(what, ok): print(('ok    ' if ok else 'FAILED ') + what); ok or bad.append(what)

with tempfile.TemporaryDirectory() as tmp:
    build.OUT = os.path.join(tmp, 'again.dat'); C, F = build.main(); test('the build gives the same file again', open(build.OUT, 'rb').read() == open(DAT, 'rb').read())
    A, W = codec.read(DAT); Y = {n: codec.decode(d, A, f) for n, (f, d) in W.items()}; G = {n: game(y) for n, y in Y.items()}
    # what is really said, of joined words
    SAID = {n: [n] for n in W}
    TEXT = {'100': 'one hundred', '500': 'five hundred', '1000': 'one thousand', '50': 'fifty', '40': 'forty', '30': 'thirty', '20': 'twenty', '10': 'ten', 'v1': 'v one', 'pullup': 'pull up', 'toolow': 'too low terrain', 'positive': 'positive rate', 'sink': 'sink rate', 'bank': 'bank angle',
        'goaround': 'go around', 'apoff': 'autopilot off', 'engine': 'engine failure', 'clear': 'clear of conflict'}
    print('\nclip        seconds kHz  bytes  loudness  peak  edge  clear(file) clear(at the player)')
    rows = []
    for n, y in Y.items():
        x = np.pad(C[n], (0, max(0, len(y) - len(C[n]))))[:len(y)]; e = build.level(np.pad(y / 127, 960), 5); l = 20 * np.log10(build.loud(y / 127)); a, b = stoi(x, y), stoi(x, G[n]); rows.append((n, l, np.abs(y).max(), max(abs(y[0]), abs(y[-1])), a, b, (np.abs(y) >= 127).mean()))
        print(f'{n:11s} {len(y) / R:5.2f}  {48 // F[n]:3d}  {len(W[n][1]):5d}  {l:6.1f} dB {np.abs(y).max():4d}  {rows[-1][3]:3d}     {a:.3f}      {b:.3f}')
    l = np.array([r[1] for r in rows]); test('loudness within 3 dB: %.1f to %.1f dB' % (l.min(), l.max()), l.max() - l.min() < 3); test('nothing clipped (share of samples at the stop: %.4f)' % max(r[6] for r in rows), max(r[6] for r in rows) < 0.002)
    test('no clicks at the ends (largest first or last sample: %d of 127)' % max(r[3] for r in rows), max(r[3] for r in rows) <= 8); test('clear: file mean %.3f, at the player mean %.3f, worst %.3f' % (np.mean([r[4] for r in rows]), np.mean([r[5] for r in rows]), min(r[5] for r in rows)), np.mean([r[5] for r in rows]) > 0.9 and min(r[5] for r in rows) > 0.75)
    size = os.path.getsize(DAT); test('size %d bytes, limit 71000' % size, size <= 71000)
    # told apart? the recogniser knows only other voices
    T = {}
    for v in ('en-us', 'en-gb-x-rp', 'en-us+m7', 'en-gb+m1'):
        build.VOICE = v
        for n in SAID: T[n, v] = mfcc(build.even(build.trim(build.speak(TEXT.get(n, n), 165, tmp))))
    def heard(x): m = mfcc(x); d = {}; [d.__setitem__(n, min(d.get(n, 1e9), dtw(m, t))) for (n, v), t in T.items()]; return min(d, key=d.get)
    rng = np.random.default_rng(3); join = lambda P, n: np.concatenate([P[w] for w in SAID[n]]); res = {}
    for how, f in (('original', lambda n: join(C, n)), ('at the player', lambda n: join(G, n)), ('with engine noise', lambda n: (lambda x: x + np.cumsum(rng.normal(0, 1, len(x))) * 0 + rng.normal(0, x.std() * 0.32, len(x)))(join(G, n).astype(float)))):
        w = [(n, h) for n in SAID for h in [heard(f(n))] if h != n]; res[how] = len(w); print(f'word recogniser, {how}: {len(SAID) - len(w)} of {len(SAID)} right' + ''.join(f'; {a} taken for {b}' for a, b in w))
    test('the words can be told apart at the player as well as before', res['at the player'] <= res['original'] + 1)
    if os.path.exists(LUA):
        t = os.path.join(tmp, 't.lua'); open(t, 'w').write('local m = dofile(arg[1]); local f = io.open(arg[2], "rb"); local s = f:read("a"); f:close(); local P = m.pack(s); for _, n in ipairs(P.names) do local o = {}; local d = m.decoder(P, n); while true do local b = d(7); if not b then break end; for i = 1, #b do o[#o + 1] = b[i] end end; print(n .. " " .. table.concat(o, " ")) end')
        o = subprocess.run(['lua5.4', t, LUA, DAT], capture_output=True, text=True); L = {l.split()[0]: np.array(l.split()[1:], int) for l in o.stdout.splitlines()}
        test('pp_voice.lua decodes the same samples (%d clips)' % len(L), set(L) == set(Y) and all(len(L[n]) == len(Y[n]) and (L[n] == Y[n]).all() for n in Y)); o.stderr and print(o.stderr)
    if OUT:
        import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
        os.makedirs(OUT, exist_ok=True); names = list(SAID); rowsn = -(-len(names) // 6); fig, ax = plt.subplots(rowsn * 2, 6, figsize=(20, rowsn * 4.4))
        for a in ax.flat: a.axis('off')
        for i, n in enumerate(names):
            for k, P in enumerate((C, G)):
                a = ax[i // 6 * 2 + k, i % 6]; a.axis('on'); a.specgram(join(P, n) + 1e-3 * rng.normal(size=len(join(P, n))), NFFT=512, Fs=R, noverlap=384, vmin=-60, vmax=10, cmap='magma'); a.set_ylim(0, 9000); a.set_title(n + (' original' if k == 0 else ' at the player'), fontsize=9); a.tick_params(labelsize=6)
        plt.tight_layout(); plt.savefig(os.path.join(OUT, 'spectrograms.png'), dpi=60)
        for nm, P in (('original', C), ('player', G)):
            f = wave.open(os.path.join(OUT, f'all_{nm}.wav'), 'wb'); f.setnchannels(1); f.setsampwidth(1); f.setframerate(R)
            f.writeframes(b''.join((np.clip(np.concatenate((join(P, n), np.zeros(12000))), -127, 127) + 128).astype(np.uint8).tobytes() for n in names)); f.close()
print('\n' + ('ALL GOOD' if not bad else 'FAILED: ' + '; '.join(bad))); sys.exit(1 if bad else 0)
