"""Makes every sound of the game: python make_sounds.py <folder with the recordings> <output folder>
Needs numpy, scipy, soundfile and ffmpeg. Loops close by construction: noise is built from whole turns, recordings are faded into themselves."""
import sys, os, json, glob, subprocess, numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, fftconvolve, resample_poly
SR = 44100; SRC, OUT = sys.argv[1], sys.argv[2]; used = {}; os.makedirs(OUT, exist_ok=True)
db = lambda d: 10 ** (d / 20)

# ---------------------------------------------------------------- building blocks
def load(name, rate=1.0):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', f'{SRC}/{name}.mp3', '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True).stdout; used[name] = 1
    x = np.frombuffer(raw, '<f4').astype(float); return x if rate == 1 else np.interp(np.arange(0, len(x) - 1, rate), np.arange(len(x)), x)
def band(x, lo=None, hi=None, order=2):
    if lo: x = sosfiltfilt(butter(order, lo, 'high', fs=SR, output='sos'), x, axis=0)
    if hi: x = sosfiltfilt(butter(order, hi, 'low', fs=SR, output='sos'), x, axis=0)
    return x
def noise(n, curve, rng):
    """Noise that closes on itself. curve: [(Hz, dB)], straight lines on a log scale."""
    f = np.fft.rfftfreq(n, 1 / SR); c = np.array(curve, float); a = db(np.interp(np.log(np.maximum(f, 1)), np.log(c[:, 0]), c[:, 1])); a[0] = 0
    x = np.fft.irfft(a * (rng.normal(size=len(f)) + 1j * rng.normal(size=len(f))), n); return x / x.std()
def drift(n, lo, hi, rng):
    """Slow, never regular wandering between lo and hi Hz, spread 1. Also closes on itself."""
    f = np.fft.rfftfreq(n, 1 / SR); k = np.where((f >= lo) & (f <= hi))[0]; s = np.zeros(len(f), complex); s[k] = (rng.normal(size=len(k)) + 1j * rng.normal(size=len(k))) / np.sqrt(f[k]); x = np.fft.irfft(s, n); return x / x.std()
def tone(n, hz, wobble, rng):
    turns = round(hz * n / SR); return 2 * np.pi * (turns * np.arange(n) / n + np.cumsum(d := drift(n, .3, 9, rng)) * hz * wobble / SR) - 2 * np.pi * np.linspace(0, d.sum() * hz * wobble / SR, n, endpoint=False)
def room(rng, size=1.0):
    """A small room full of steel boxes: a handful of early echoes, then a short dull tail, different in each ear."""
    n = int(.42 * SR * size); t = np.arange(n) / SR; out = np.zeros((n, 2))
    for ch in (0, 1):
        for i in range(40): k = int((.0015 + .034 * size * rng.random()) * SR); out[k, ch] += rng.choice([-1, 1]) * .1 * np.exp(-k / SR / .018)
        w = rng.normal(size=n); tail = band(w, 180, 900) * np.exp(-t / (.085 * size)) + band(w, 900, 3500) * np.exp(-t / (.05 * size)) * .8 + band(w, 3500, 11000) * np.exp(-t / (.022 * size)) * .6
        out[:, ch] += tail * .11 * np.minimum(1, t / .006)
    return out / np.sqrt((out ** 2).sum(0))
R = np.random.default_rng; ROOM, YARD = room(R(1)), room(R(2), 2.2)
def place(x, wet=.4, ir=ROOM, loop=False, pan=0.0):
    """Puts a dry sound in the room. A loop's echo runs on into its own start."""
    if loop: w = np.stack([np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir[:, c], len(x)), len(x)) for c in (0, 1)], 1)
    else: x = np.concatenate([x, np.zeros(len(ir))]); w = np.stack([fftconvolve(x, ir[:, c])[:len(x)] for c in (0, 1)], 1)
    return x[:, None] * np.array([1 - max(0, pan), 1 + min(0, pan)]) + wet * w
def closing(x, fade=1.5):
    k = int(fade * SR); a = np.sin(np.linspace(0, np.pi / 2, k)); y = x[k:].copy(); y[-k:] = y[-k:] * a[::-1] + x[:k] * a; return y
def body(rng, lo, hi, count, die, n=.12):
    """What a tap on a metal or plastic box sounds like: many clashing resonances, high ones gone first, and a touch of the contact itself."""
    t = np.arange(int(n * SR)) / SR; y = np.zeros(len(t))
    for f in np.exp(rng.uniform(np.log(lo), np.log(hi), count)): y += rng.normal() * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (die * (lo / f) ** .6 * rng.uniform(.6, 1.4)))
    c = band(rng.normal(size=len(t)), lo, min(9000, hi * 2)) * np.exp(-t / .0012); return y / abs(y).max() + .8 * c / abs(c).max()
def hits(n, times, amps, bodies, rng):
    """Taps that never repeat exactly: each one mixes the bodies differently."""
    out = np.zeros(n)
    for b in bodies: tr = np.zeros(n); np.add.at(tr, (np.array(times) * SR).astype(int) % n, np.array(amps) * rng.uniform(.1, 1, len(times))); out += np.fft.irfft(np.fft.rfft(tr) * np.fft.rfft(b, n), n)
    return out
report = {}
def save(name, x, rms=None, peak=None):
    x = np.asarray(x, float); x = x if x.ndim == 2 else np.stack([x, x], 1); x = x - x.mean(0)
    k = db(rms) / np.sqrt((x ** 2).mean()) if rms is not None else db(peak) / abs(x).max(); k = min(k, .9 / abs(x).max()); x = x * k
    sf.write(f'{OUT}/{name}.wav', x, SR, subtype='PCM_16'); report[name] = {'seconds': round(len(x) / SR, 2), 'rms': round(20 * np.log10(np.sqrt((x ** 2).mean())), 1), 'peak': round(20 * np.log10(abs(x).max()), 1)}

# ---------------------------------------------------------------- loops: machines
def breathing(n, curve, rng, depth=2.4):
    """Rushing air. Three parts of the spectrum swell and fade on their own, which is what makes it sound like air and not like a radio."""
    cuts = [(None, 300), (300, 1500), (1500, None)]; x = noise(n, curve, rng); f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(x); y = np.zeros(n); g = [1 / (1 + (f / 300) ** 4), None, 1 - 1 / (1 + (f / 1500) ** 4)]; g[1] = 1 - g[0] - g[2]
    for q in g: y += np.fft.irfft(X * q, n) * db(depth * (.75 * drift(n, .08, 1.2, rng) + .5 * drift(n, 1.2, 7, rng)))
    return y
for i, secs in enumerate([19, 23, 27, 31]): # four fans of different lengths, so no two machines ever line up
    r = R(100 + i); n = secs * SR; hz = 236 * [1, 1.06, .95, 1.11][i]
    save(f'fan_air_{i + 1}', place(breathing(n, [(20, -34), (90, -12), (250, 0), (700, -2), (1600, -9), (4000, -20), (9000, -33), (16000, -50)], r), .4, loop=True), rms=-20)
    p = tone(n, hz, .005, r); swell = lambda d: db(d * drift(n, .15, 6, r)); y = sum(a * np.sin(k * p + r.uniform(0, 6)) * swell(2.6) for k, a in [(1, 1), (2, .5), (3, .16)]) + .22 * np.sin(tone(n, hz / 7 * 2, .006, r)) * swell(2)
    save(f'fan_tone_{i + 1}', place(y, .45, loop=True), rms=-20)
r = R(7); n = 21 * SR; t, amps, ts = 0, [], [] # a worn bearing: loose taps in clusters that come and go, over a dry growl
gate = drift(n, .15, 2.2, r)
while t < 20.98: amps.append(max(.04, .45 + .4 * gate[int(t * SR)]) * r.lognormal(0, .5)); ts.append(t); t += 1 / 23 * r.normal(1, .16) * (2 if r.random() < .12 else 1)
bod = [body(r, 420, 2600, 16, .011) for _ in range(5)] + [body(r, 1500, 5200, 12, .005) * .4 for _ in range(2)]; growl = noise(n, [(20, -60), (200, -14), (450, 0), (900, -4), (2500, -24), (16000, -60)], r) * (1 + .7 * np.sin(tone(n, 23, .03, r))) * np.maximum(.1, .5 + .35 * gate)
y = hits(n, ts, amps, bod, r); save('fan_worn', place(y / y.std() + .55 * growl / growl.std(), .4, loop=True), rms=-22)
r = R(8); n = 26 * SR; tick = [load(f'opengameart/clock_tick-{k}', v) for k, v in ((3, .72), (4, .78))]; ts = [] # a disk whose arm keeps trying: real ticks, slowed down, in uneven groups
t = .6
while t < 24.5:
    for _ in range(r.integers(2, 6)): ts.append(t); t += r.uniform(.13, .24)
    t += r.uniform(1.2, 4.2)
y = hits(n, ts, r.uniform(.5, 1, len(ts)), [band(k / abs(k).max(), 250, 5000) for k in tick], r); save('disk_failing', place(y, .45, loop=True), peak=-9)
r = R(9); x = band(load('opengameart/electric-1'), 400, 5200, 1); n = 24 * SR; y = np.zeros(n); t = .4 # a tired power supply: small real crackles, now and then
while t < 22: d = r.uniform(.05, .22); k = int(d * SR); a = r.integers(0, len(x) - k); y[int(t * SR):int(t * SR) + k] += x[a:a + k] * np.hanning(k) ** .5 * r.uniform(.3, 1); t += r.exponential(.9) + .15
save('supply_failing', place(y, .45, loop=True), peak=-10)
r = R(10); n = 18 * SR; p = tone(n, 100, .0012, r); y = sum(a * np.sin(k * p + r.uniform(0, 6)) * db(1.6 * drift(n, .2, 8, r)) for k, a in [(1, .8), (2, 1), (3, .55), (4, .4), (6, .22), (8, .1)]); save('breaker_hot', place(y + .25 * band(noise(n, [(20, -40), (400, 0), (2400, -20), (16000, -60)], r) * (np.sin(p) > .3), 200, 3000), .4, loop=True), rms=-24)
for i, (rec, rate) in enumerate([('freesound/fridge-1', .94), ('freesound/fridge-1', .88)]): x = closing(band(load(rec, rate), 40, 3800)); x = np.roll(x, i * 4 * SR); save(f'compressor_{i + 1}', place(x, .4, loop=True), rms=-22)
for i, secs in enumerate([29, 33]): r = R(120 + i); save(f'handler_air_{i + 1}', place(breathing(secs * SR, [(20, -20), (60, -2), (160, 0), (400, -7), (1000, -17), (3000, -31), (9000, -46), (16000, -60)], r, 1.4), .4, loop=True), rms=-20)
r = R(12); save('filter_clogged', place(breathing(25 * SR, [(20, -60), (400, -30), (760, -4), (900, 0), (1080, -4), (1900, -18), (5000, -36), (16000, -60)], r, 3), .4, loop=True), rms=-24)
r = R(13); save('room', place(breathing(37 * SR, [(20, -12), (50, 0), (120, -5), (300, -16), (900, -30), (4000, -46), (16000, -60)], r, 1.6), .4, loop=True), rms=-26) # an empty room is never quite silent
save('generator', place(closing(band(load('freesound/generator-2'), 45, 2600)), .5, YARD, loop=True), rms=-22)
for name, times, secs in (('battery', [.3, .62], 9), ('battery_low', [.2, .46, .72], 4)): # a small buzzer in a steel box, not a test tone
    n = secs * SR; y = np.zeros(n)
    for t0 in times: k = int(.13 * SR); q = np.arange(k) / SR; y[int(t0 * SR):int(t0 * SR) + k] += (np.sin(2 * np.pi * 1480 * q) + .3 * np.sin(2 * np.pi * 2960 * q) + .12 * np.sin(2 * np.pi * 4440 * q)) * np.minimum(1, q / .006) * np.exp(-q / .055)
    save(name, place(y, .9, loop=True), peak=-14)

# ---------------------------------------------------------------- one-shots: hands and switches. Four of each, so the ear never hears the same one twice
def mixed(parts, r):
    end = max(int(t * SR) + len(x) for t, g, x in parts); y = np.zeros(end)
    for t, g, x in parts: k = int(max(0, t + r.normal(0, .004)) * SR); k = min(k, end - len(x)); y[k:k + len(x)] += x / abs(x).max() * g * db(r.normal(0, 1))
    return y
def shots(name, make, peak, wet=.4, ir=ROOM):
    for v in range(4):
        r = R(hash_(name) + v); y = mixed(make(v, lambda a, b: r.uniform(a, b)), r); k = int(.004 * SR); y[-k:] *= np.linspace(1, 0, k); x = place(y, wet, ir); e = np.where(abs(x).max(1) > abs(x).max() * .003)[0][-1]; x = x[:e + 1].copy(); k = min(len(x), int(.03 * SR)); x[-k:] *= np.linspace(1, 0, k)[:, None]; save(f'{name}_{v + 1}', x, peak=peak)
hash_ = lambda s: sum(ord(c) * (i + 3) for i, c in enumerate(s))
L = load; U = 'ui-audio/switch'; I = 'impact-sounds/'; G = 'rpg-audio/'
shots('plug_data', lambda v, u: [(0, .25, band(L(I + f'impactGeneric_light_00{v}', u(1.2, 1.4)), 500)), (.045, 1, band(L(U + str([2, 5, 9, 12][v]), u(.92, 1.05)), 350, 9000))], -13)
shots('plug_power', lambda v, u: [(0, .35, band(L(G + f'cloth{v + 1}', 1.5)[:int(.12 * SR)], 300, 5000)), (.07, 1, L(I + f'impactPlank_medium_00{v}', u(1.25, 1.4))[:int(.25 * SR)]), (.075, .4, L(U + str([7, 8, 10, 13][v]), .8))], -13)
shots('unplug', lambda v, u: [(0, .8, band(L(U + str([3, 6, 11, 14][v]), u(1.05, 1.2)), 300, 8000)), (.02, .3, band(L(G + f'cloth{v + 1}', 1.7)[:int(.14 * SR)], 400, 6000))], -15)
shots('slide_in', lambda v, u: [(0, .4, band(L(G + 'cloth' + str(v % 2 + 1), u(.7, .8))[:int(.5 * SR)], 200, 3200)), (.12, .18, band(L(G + 'drawKnife' + str(v % 3 + 1), .6), 400, 3500)), (.47, 1, L(I + f'impactPlate_light_00{v}', u(.68, .76))[:int(.35 * SR)]), (.5, .5, L(G + 'metalLatch', u(.9, 1.05)))], -12)
shots('slide_out', lambda v, u: [(0, .6, L(G + 'metalLatch', u(1, 1.15))), (.08, .5, band(L(G + 'cloth' + str(v % 2 + 3), u(.7, .8))[:int(.5 * SR)], 200, 3200))], -14)
shots('part_in', lambda v, u: [(0, .3, band(L(G + f'cloth{v + 1}', 1.6)[:int(.15 * SR)], 400, 5000)), (.1, 1, L(G + 'metalClick', u(.95, 1.15))[:int(.2 * SR)]), (.11, .4, L(I + f'impactTin_medium_00{v}', u(1.1, 1.3)))], -14)
shots('part_out', lambda v, u: [(0, 1, L(U + str([15, 16, 19, 22][v]), u(.8, .9))), (.05, .4, band(L(G + f'cloth{v + 1}', 1.5)[:int(.2 * SR)], 400, 5000))], -15)
shots('lid', lambda v, u: [(0, 1, L(I + f'impactPlate_light_00{v}', u(.8, .9))), (.06, .4, L(I + f'impactTin_medium_00{v}', .8))], -14)
shots('button', lambda v, u: [(0, 1, band(L(U + str([20, 23, 26, 29][v]), u(.85, .95)), 250, 7000))], -17)
shots('breaker', lambda v, u: [(0, 1, L(f'opengameart/lever-{v % 2 + 1}', u(.8, .92))), (.006, .3, L(I + f'impactTin_medium_00{v}', u(.6, .7))), (.02, .3, L(I + f'impactSoft_medium_00{v}', .7))], -9)
shots('contactor', lambda v, u: [(0, 1, L(I + f'impactPlate_heavy_00{v}', u(.5, .56))), (.045, .7, L(I + f'impactSoft_heavy_00{v}', .8)), (.06, .4, L(G + 'metalLatch', .5))], -10, .8, YARD)
shots('set_down', lambda v, u: [(0, 1, L(I + f'impactSoft_heavy_00{v}', u(.85, 1))), (.01, .3, L(I + f'impactPlate_light_00{v}', .7))], -12)
def spin_up(v, u): # the generator itself, dragged round by its starter until it catches
    x = band(L('freesound/generator-2'), 60, 3000); n = int(3.1 * SR); q = np.arange(n) / SR; catch = 1.9 + .2 * v; speed = np.where(q < catch, .42 + .05 * np.sin(2 * np.pi * 2.7 * q), .42 + .58 * (1 - np.exp(-(q - catch) / .3)))
    y = np.interp((1 + v) * SR + np.cumsum(speed), np.arange(len(x)), x); return [(0, 1, y * np.where(q < catch, .35 + .3 * np.maximum(0, np.sin(2 * np.pi * 2.7 * q)), .9) * np.minimum(1, q / .08) * np.minimum(1, (3.1 - q) / .6))]
shots('starter', spin_up, -14, .6, YARD)
shots('belt', lambda v, u: [(0, 1, band(L(G + f'creak{v % 3 + 1}', u(.75, .9)), 200, 3500)), (.5, .5, L(I + f'impactSoft_heavy_00{v}', .7))], -14)
# ---------------------------------------------------------------- the same acts in the Toy box look: wood and plastic, no metal
W = I + 'impactWood_'; T = 'opengameart/plastic-'
shots('toy_plug_data', lambda v, u: [(0, 1, L(W + f'light_00{v}', u(1.35, 1.55))[:int(.12 * SR)])], -14)
shots('toy_plug_power', lambda v, u: [(0, .5, L(W + f'light_00{v}', u(1.05, 1.15))[:int(.15 * SR)]), (.06, 1, L(W + f'medium_00{v}', u(1, 1.1))[:int(.2 * SR)])], -13)
shots('toy_unplug', lambda v, u: [(0, 1, L(W + f'light_00{v}', u(1.15, 1.25))[:int(.1 * SR)]), (.03, .3, band(L(G + f'cloth{v + 1}', 1.6)[:int(.14 * SR)], 300, 5000))], -15)
shots('toy_slide_in', lambda v, u: [(0, .35, band(L(G + 'cloth' + str(v % 2 + 1), u(.7, .8))[:int(.5 * SR)], 200, 2500)), (.45, 1, L(W + f'heavy_00{v}', u(.9, 1))[:int(.3 * SR)])], -12)
shots('toy_slide_out', lambda v, u: [(0, .5, L(W + f'medium_00{v}', u(.9, 1))[:int(.2 * SR)]), (.06, .5, band(L(G + 'cloth' + str(v % 2 + 3), u(.7, .8))[:int(.5 * SR)], 200, 2500))], -14)
shots('toy_part_in', lambda v, u: [(0, .4, band(L(T + str(v + 1), 1.2)[:int(.2 * SR)], 200, 7000)), (.1, 1, L(W + f'light_00{v}', u(.95, 1.05))[:int(.2 * SR)])], -14)
shots('toy_part_out', lambda v, u: [(0, 1, L(W + f'light_00{v}', u(.85, .92))[:int(.2 * SR)])], -15)
shots('toy_button', lambda v, u: [(0, 1, L(W + f'light_00{v}', u(1.6, 1.8))[:int(.06 * SR)])], -17)
shots('toy_breaker', lambda v, u: [(0, 1, L(W + f'medium_00{v}', u(.75, .85))[:int(.25 * SR)]), (.012, .4, band(L(T + str(v + 1), .9)[:int(.2 * SR)], 200, 6000))], -9)
shots('toy_set_down', lambda v, u: [(0, 1, L(W + f'heavy_00{v}', u(.68, .76))[:int(.35 * SR)])], -12)
json.dump({'sounds': report, 'recordings': sorted(used)}, open(f'{OUT}/sounds.json', 'w'), indent=1)
# ---------------------------------------------------------------- small files for the game
for f in glob.glob(f'{OUT}/*.wav'): subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', f, '-c:a', 'libvorbis', '-q:a', '1', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', f[:-3] + 'ogg'], check=True); os.remove(f)
