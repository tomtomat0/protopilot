#!/usr/bin/env python3
"""Makes the sounds of the cockpit voice: python3 suite/voice/build.py [out file]   (needs ffmpeg and numpy; no network)
Then: python3 suite/voice/check.py"""
import sys, os, subprocess, tempfile, hashlib, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import codec
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../src/pp_voice.dat')
VOICE, PITCH, LIMIT = 'en-us+m3', 38, 70000      # (the first two: only for the word recogniser in check.py)
# recorded once with a neural voice (Qwen3-TTS 1.7B, Apache 2.0; a cockpit voice made up for this, of no real person): takes/NAME.flac, the best of six each
TAKES = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'takes')
CLIPS = ['1000', '500', '100', '50', '40', '30', '20', '10', 'retard', 'v1', 'rotate', 'positive', 'minimums', 'sink', 'terrain', 'pullup', 'toolow', 'bank', 'speed', 'goaround', 'apoff', 'traffic', 'engine', 'climb', 'descend', 'clear']
FILTER = 'highpass=f=130,equalizer=f=3000:t=o:w=1.5:g=4,acompressor=threshold=0.08:ratio=3:attack=4:release=60:makeup=2'
R = 48000

def speak(text, wpm, tmp):
    a, b = os.path.join(tmp, 'a.wav'), os.path.join(tmp, 'b.raw')
    subprocess.run(['espeak-ng', '-v', VOICE, '-s', str(wpm), '-p', str(PITCH), '-a', '100', '-w', a, text], check=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', a, '-af', FILTER, '-ar', str(R), '-ac', '1', '-f', 'f32le', b], check=True)
    return np.fromfile(b, '<f4').astype(float)
def take(n): return np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(TAKES, n + '.flac'), '-af', FILTER, '-ar', str(R), '-ac', '1', '-f', 'f32le', '-'], check=True, capture_output=True).stdout, '<f4').astype(float)
def level(x, ms=10): n = R * ms // 1000; k = np.ones(n) / n; return np.sqrt(np.convolve(x * x, k, 'same'))
def loud(x):      # loudness of the parts that sound, the deep ones count less (as the ear hears it)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / R); y = np.fft.irfft(X * f ** 2 / (f ** 2 + 400 ** 2), len(x)); e = level(y, 20); return np.sqrt((e[e > e.max() * 0.2] ** 2).mean())
def trim(x):      # silence off both ends, soft edges
    e = level(x, 4); k = np.nonzero(e > 0.035 * e.max())[0]; x = x[max(k[0] - 48, 0):k[-1] + 240].copy(); n = 96; x[:n] *= np.linspace(0, 1, n); x[-240:] *= np.linspace(1, 0, 240); return x
def even(x):      # equal loudness, the peaks rounded off
    for _ in range(12): x = x * (0.21 / loud(x)); x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + 0.33 * np.tanh((np.abs(x) - 0.6) / 0.33)), x)
    return x * 127
def to(x, rate):      # another sample rate; the high tones a little louder, because straight lines between the samples swallow them
    n = int(round(len(x) * rate / R)); X = np.fft.rfft(np.pad(x, (0, 2 * R - len(x)))); f = np.fft.rfftfreq(2 * R, 1 / R); lim = rate / 2 - 500
    X = X * np.minimum(1 / np.sinc(np.minimum(f, lim) / rate) ** 2, 1.7) * np.clip((lim + 400 - f) / 400, 0, 1); return np.fft.irfft(X[:rate + 1], 2 * rate)[:n] * rate / R
def high(x):      # the share of the sound that 12 kHz cannot carry
    p = np.abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / R); return p[(f > 5300) & (f < 7500)].sum() / p.sum()

def main():
    C = {n: even(trim(take(n))) for n in CLIPS}
    # 16 kHz (4.1 KB a second) for those that live from sharp sounds, 12 kHz (3.1 KB) for the others until all of them fit
    f = {n: 3 for n in C}; size = lambda: sum(-(-len(x) * (1 / f[n]) // 120) * 31 for n, x in C.items())
    for n in sorted(C, key=lambda n: high(C[n])):
        if size() <= LIMIT: break
        f[n] = 4
    A = codec.predictors([to(x, R // f[n]) for n, x in C.items()]); D = {}
    for k in (3, 4):
        N = [n for n in C if f[n] == k]
        if N:
            X = [np.clip(to(C[n], R // k), -127, 127) for n in N]; F, S = codec.encode(codec.pad(X), A)
            for n, x, a, b in zip(N, X, F, S): m = -(-len(x) // 120) * 120; D[n] = codec.pack(a[:m // 60], b[:m])
    head = 'PPVOICE1\n' + ' '.join(map(str, A.flatten())) + ''.join(f'\n{n} {f[n]} {len(D[n])}' for n in C) + '\n\n'; s = head.encode() + b''.join(D[n] for n in C)
    open(OUT, 'wb').write(s)
    print('%d clips, %.1f s, %d bytes, sha256 %s' % (len(C), sum(map(len, C.values())) / R, len(s), hashlib.sha256(s).hexdigest()[:16])); return C, f
if __name__ == '__main__': main()
