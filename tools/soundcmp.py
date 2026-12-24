"""How well a recording (RECORD=file, port/coreaudio.c) matches the file it should be playing: soundcmp.py <recording.raw> <original>...
For two-second pieces of the recording, the best correlation with any place in the original: 1.0 is the same sound, below 0.3 is chance."""
import subprocess, sys
import numpy as np
R = 11025
def load(args): return np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', *args, '-ac', '1', '-ar', str(R), '-f', 's16le', '-'], capture_output=True).stdout, np.int16).astype(np.float64)
rec = load(['-f', 's16le', '-ar', '44100', '-ac', '2', '-i', sys.argv[1]])
for path in sys.argv[2:]:
    o = load(['-i', path]); n = 2 * R; size = 1 << int(np.ceil(np.log2(len(o) + n))); O = np.fft.rfft(o, size); c2 = np.concatenate(([0], np.cumsum(o * o))); e = np.sqrt(np.maximum(c2[n:] - c2[:-n], 1)); out = []
    for t in range(0, len(rec) - n, n):
        p = rec[t:t + n]
        if np.abs(p).max() < 200: out.append('quiet'); continue
        c = np.fft.irfft(O * np.conj(np.fft.rfft(p, size)), size)[:len(o) - n + 1] / (e * np.linalg.norm(p)); k = int(np.argmax(np.where(e > 200 * 10, c, 0))); out.append(f'{c[k]:.2f}@{k / R:.2f}s')
    print(path.split('/')[-1], ' '.join(out))
