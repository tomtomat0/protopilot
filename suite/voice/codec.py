"""Sound format of the cockpit voice (pp_voice.dat): 2 bits a sample, the step size follows the sound, and every 60 samples choose one of 16
predictors (value = a1 x last + a2 x the one before). The encoder looks ahead and keeps the best ways, so the file sounds better than one written
sample by sample. The player computer makes 48 kHz out of it with straight lines between the samples. Whole numbers only: decoder = pp_voice.lua, bit for bit."""
import numpy as np
BLK, TOP = 60, 47                                            # samples with one predictor; highest step
STEP = np.floor(4 * 1.1 ** np.arange(TOP + 1) + 0.5).astype(int)
ADJ, LV = np.array([-1, 2]), np.array([1, 3])                # small / big code: step index change, half steps

def pad(L): n = max(map(len, L)); return np.array([np.pad(x, (0, n - len(x))) for x in L])

def predictors(L, K=16, rounds=40):
    """the K pairs (a1, a2) / 64 that fit these sounds best"""
    R = []
    for x in L:
        x = np.pad(x, (2, BLK))
        for i in range(2, len(x) - BLK, BLK):
            z, y, w = x[i:i + BLK], x[i - 1:i + BLK - 1], x[i - 2:i + BLK - 2]; R.append([z @ z, z @ y, z @ w, y @ y, y @ w, w @ w])
    R = np.array(R); R = R[R[:, 0] > R[:, 0].max() * 1e-5]; R /= R[:, :1]
    def err(a): return R[:, 0:1] - 2 * a[:, 0] * R[:, 1:2] - 2 * a[:, 1] * R[:, 2:3] + a[:, 0] ** 2 * R[:, 3:4] + 2 * a[:, 0] * a[:, 1] * R[:, 4:5] + a[:, 1] ** 2 * R[:, 5:6]
    rng = np.random.default_rng(1); a = np.stack([rng.uniform(-0.5, 1.9, K), rng.uniform(-0.95, 0.4, K)], 1)
    for _ in range(rounds):
        k = err(a).argmin(1)
        for j in range(K):
            r = R[k == j].sum(0) if (k == j).any() else R[rng.integers(len(R))]
            a[j] = np.linalg.solve(np.array([[r[3] * 1.0005, r[4]], [r[4], r[5] * 1.0005]]), r[1:3])
    return np.round(a[a[:, 0].argsort()] * 63).astype(int)

def encode(X, A, B=12):
    """X: (clips, samples) -128..127 -> predictor of every block, code of every sample. Keeps the B best ways for each predictor"""
    C, N = X.shape; N = -(-N // (2 * BLK)) * 2 * BLK; X = np.pad(X, ((0, 0), (0, N - X.shape[1]))) * 16; F = len(A)
    r, r3, f3 = np.arange(C)[:, None], np.arange(C)[:, None, None], np.arange(F)[None, :, None]
    y1 = np.zeros((C, B), np.int64); y2, ix = y1.copy(), y1.copy(); cost = np.full((C, B), 1e18); cost[:, 0] = 0; hist = []
    mag, sg = np.array([0, 1, 0, 1]), np.array([1, 1, -1, -1]); a1, a2 = A[:, 0][None, :, None], A[:, 1][None, :, None]
    for b0 in range(0, N, BLK):
        Y1, Y2, I, Q = (np.repeat(v[:, None, :], F, 1) for v in (y1, y2, ix, cost)); par = np.empty((BLK, C, F, B), np.int16); cod = np.empty((BLK, C, F, B), np.int8)
        for n in range(BLK):
            v = np.clip(((a1 * Y1 + a2 * Y2) >> 6)[..., None] + sg * ((STEP[I][..., None] * LV[mag]) >> 1), -2047, 2047)
            c = (Q[..., None] + (v - X[:, b0 + n][:, None, None, None]) ** 2).reshape(C, F, 4 * B); k = np.argpartition(c, B - 1, 2)[:, :, :B]; p, m = k // 4, k % 4
            Q = c[r3, f3, k]; Y2 = Y1[r3, f3, p]; Y1 = v[r3, f3, p, m]; I = np.clip(I[r3, f3, p] + ADJ[mag[m]], 0, TOP); par[n], cod[n] = p, m
        q = Q.reshape(C, F * B); k = np.argpartition(q, B - 1, 1)[:, :B]; f, j = k // B, k % B
        y1, y2, ix, cost = Y1[r, f, j], Y2[r, f, j], I[r, f, j], q[r, k]; cost = cost - cost.min(1, keepdims=True); hist.append((par, cod, f, j))
    k = cost.argmin(1); cc = np.arange(C); codes = np.empty((C, N), int); filt = np.empty((C, N // BLK), int)
    for b in range(len(hist) - 1, -1, -1):
        par, cod, f, j = hist[b]; ff, jj = f[cc, k], j[cc, k]; filt[:, b] = ff
        for n in range(BLK - 1, -1, -1): codes[:, b * BLK + n] = cod[n, cc, ff, jj]; jj = par[n, cc, ff, jj]
        k = jj
    return filt, codes

def pack(filt, codes):      # 31 bytes = 2 blocks: both predictors, then 120 codes, the first in the lowest bits
    o = bytearray()
    for b in range(0, len(filt), 2):
        o.append(int(filt[b] + 16 * filt[b + 1])); c = codes[b * BLK:(b + 2) * BLK].reshape(-1, 4); o += bytes((c[:, 0] + 4 * c[:, 1] + 16 * c[:, 2] + 64 * c[:, 3]).astype(np.uint8))
    return bytes(o)

def decode(data, A, factor):
    """as the player computer does it: samples at 48 kHz, -128..127"""
    y1 = y2 = ix = 0; out = []
    for p in range(0, len(data), 31):
        for i in range(120):
            if i % 60 == 0: a1, a2 = map(int, A[data[p] % 16 if i == 0 else data[p] // 16])
            c = data[p + 1 + i // 4] >> (2 * (i % 4)) & 3; d = (int(STEP[ix]) * (3 if c & 1 else 1)) >> 1
            v = max(-2047, min(2047, ((a1 * y1 + a2 * y2) >> 6) + (-d if c > 1 else d))); ix = max(0, min(TOP, ix + (2 if c & 1 else -1)))
            out += [(y1 * factor + (v - y1) * k) // (16 * factor) for k in range(1, factor + 1)]; y2, y1 = y1, v
    return np.array(out)

def read(path):
    s = open(path, 'rb').read(); h, d = s.split(b'\n\n', 1); h = h.decode().split('\n'); assert h[0] == 'PPVOICE1'; A = np.array(h[1].split(), int).reshape(-1, 2); W = {}; p = 0
    for l in h[2:]: n, f, b = l.split(); W[n] = (int(f), d[p:p + int(b)]); p += int(b)
    assert p == len(d); return A, W
