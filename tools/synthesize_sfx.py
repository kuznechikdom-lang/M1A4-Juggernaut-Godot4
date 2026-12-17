"""Rebuild the original mono, 48 kHz game effects with Python and NumPy."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1] / "audio" / "sfx"
RATE = 48000
TAU = np.pi * 2
RNG = np.random.default_rng(8642)


def time(duration):
    return np.arange(round(duration * RATE)) / RATE


def noise(t, low, high):
    # A periodic noise bed with soft shoulders avoids filter transients at loop joins.
    freq = np.fft.rfftfreq(len(t), 1 / RATE)
    response = np.exp(-(freq / high) ** 4) * (1 - np.exp(-(freq / low) ** 4))
    x = np.fft.irfft(np.fft.rfft(RNG.standard_normal(len(t))) * response, n=len(t))
    return x / x.std()


def decay(t, duration, attack=.001):
    return -np.expm1(-t / attack) * np.exp(-t / duration)


def thump(t, low, length):
    phase = low * t + 2.45 * (1 - np.exp(-t / .022))
    return np.sin(TAU * phase) * decay(t, length, .004)


def clang(t, base, tail):
    out = np.zeros_like(t)
    for partial, level in [(1, .84), (1.51, .47), (2.79, .37), (4.78, .32), (7.4, .18), (12.36, .12)]:
        mod = 1.7 * np.sin(TAU * t * base * .691) * np.exp(-t * 50)
        out += level * np.sin(TAU * t * base * partial + mod) * decay(t, tail / partial**.42)
    return out + .56 * noise(t, 600, 7000) * decay(t, .018)


def late(x, seconds):
    offset = round(seconds * RATE)
    result = np.zeros_like(x)
    result[offset:] = x[:-offset]
    return result


def grains(t, density):
    # Short decaying bursts, with the envelope wrapped at both ends.
    impulses = RNG.random(len(t)) < density / RATE
    envelope = np.exp(-t / .0023)
    return np.fft.irfft(np.fft.rfft(impulses) * np.fft.rfft(envelope), n=len(t))


def motor(t, pitch, wobble):
    phase = TAU * pitch * t + wobble * np.sin(TAU * t) + .75 * np.sin(TAU * t * 9)
    return np.sin(phase) + .32 * np.sin(phase * 2) + .17 * np.sin(phase * 4)


def write(name, signal, loop=False):
    x = np.tanh(signal * .79)
    x -= x.mean()
    if not loop:
        x[:30] *= np.linspace(0, 1, 30)
        x[-2400:] *= np.linspace(1, 0, 2400)
    x *= .89 / np.max(np.abs(x))
    pcm = np.rint(x * 32767).astype('<i2')
    with wave.open(str(OUT / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())
    assert np.isfinite(x).all() and np.max(np.abs(pcm)) < 30000
    print(f"{name:16s} {len(pcm)/RATE:.2f}s  RMS {20*np.log10(x.std()):5.1f} dBFS")


def bake():
    OUT.mkdir(exist_ok=True, parents=True)
    t = time(.64)
    shoe = 1.35 * thump(t, 73, .076) + .37 * noise(t, 90, 530) * decay(t, .052)
    write("step_steel", shoe + .63 * clang(t, 328, .088) + late(.38 * clang(t, 566, .056), .038))
    write("step_sand", shoe + .83 * noise(t, 220, 3500) * (.27 + grains(t, 240)) * decay(t, .095, .009))
    write("dock", clang(t, 527, .055) + late(clang(t, 274, .065), .046) + thump(t, 128, .06))
    write("embed", thump(t, 99, .073) + clang(t, 573, .085) + late(.48 * clang(t, 292, .09), .02))
    write("recoil", thump(t, 85, .09) + clang(t, 135, .068) + late(.77 * clang(t, 287, .082), .092))
    t = time(1.15)
    write("armor", clang(t, 167, .185) + 1.3 * thump(t, 58, .14) + late(.62 * clang(t, 394, .124), .051))
    write("lock", 1.3 * thump(t, 61, .095) + clang(t, 174, .096) + late(.48 * clang(t, 887, .165), .139))
    write("launch", clang(t, 232, .071) + thump(t, 107, .065) + noise(t, 420, 6350) * decay(t, .119, .005))
    jet = noise(t, 68, 1670) + .3 * noise(t, 1500, 7100)
    write("boost", thump(t, 52, .18) + jet * decay(t, .219, .017) + late(jet * decay(t, .24, .08), .066))
    t = time(2.14)
    concussion = 1.7 * thump(t, 44, .236) + 1.27 * noise(t, 34, 228) * decay(t, .29, .014)
    crack = 1.8 * noise(t, 350, 9300) * decay(t, .036) + noise(t, 125, 1620) * decay(t, .144)
    report = concussion + crack + .32 * late(crack, .143) + .16 * late(crack, .291)
    write("blast", report + .22 * noise(t, 70, 650) * decay(t, .56, .12))
    write("impact", .74 * concussion + .62 * noise(t, 150, 1620) * decay(t, .32) + .25 * late(crack, .082))
    t = time(2)
    write("servo", .35 * motor(t, 198, 9) + .16 * motor(t, 403, 13) + .13 * noise(t, 235, 1790), True)
    write("winch", .24 * motor(t, 572, 14) + .16 * motor(t, 293, 8) + .3 * noise(t, 1360, 6400), True)
    grit = noise(t, 276, 5360) * grains(t, 145)
    write("slide_sand", .47 * noise(t, 53, 620) + .23 * noise(t, 530, 3350) + .28 * grit, True)
    scrape = .22 * motor(t, 927, 35) + .39 * noise(t, 210, 3850) + .28 * noise(t, 87, 510)
    write("slide_metal", scrape + .41 * grit, True)
    write("hydraulics", .52 * motor(t, 79, 6) + .14 * motor(t, 396, 44) + .22 * noise(t, 80, 980), True)


if __name__ == "__main__":
    bake()
