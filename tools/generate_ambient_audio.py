"""Original procedural StudyFlow audio; no samples/recordings, no MIDI or borrowed melodies.

Requires Python 3, numpy, scipy, and ffmpeg to REGENERATE assets (not needed by Flutter).
From the repository root: python tools/generate_ambient_audio.py
Outputs overwrite only nature.mp3, rain.mp3, lofi.mp3, piano.ogg.
"""
from pathlib import Path
import subprocess
import numpy as np
from scipy.signal import butter, sosfilt

SR = 22050
DURATION = 32
N = SR * DURATION
T = np.arange(N, dtype=np.float64) / SR
OUT = Path(__file__).resolve().parents[1] / 'assets' / 'audio'
OUT.mkdir(parents=True, exist_ok=True)


def smooth_noise(seed, cutoff, order=2):
    rng = np.random.default_rng(seed)
    white = rng.standard_normal(N)
    filtered = sosfilt(butter(order, cutoff, 'lowpass', fs=SR, output='sos'), white)
    return filtered / max(np.std(filtered), 1e-8)


def tone(freq, when, length, amp, harmonics=(1.0, .21, .08), decay=2.0):
    start = int(when * SR)
    length_n = min(int(length * SR), N - start)
    if start < 0 or length_n <= 0:
        return np.zeros(N)
    u = np.arange(length_n) / SR
    env = (1 - np.exp(-u * 65)) * np.exp(-decay * u / max(length, 0.1))
    env *= np.clip((length-u)/.11, 0, 1)
    sig = sum((h / (k + 1)**.12) * np.sin(2*np.pi*freq*(k + 1)*u) for k,h in enumerate(harmonics))
    result = np.zeros(N)
    result[start:start+length_n] = sig * env * amp
    return result


def cyclical_blend(signal, blend_seconds=1.5):
    # Blend tail into head to avoid a hard click on loop playback.
    blend = int(SR*blend_seconds)
    a = np.linspace(0, 1, blend, endpoint=False)
    signal[:blend] = signal[:blend] * a + signal[-blend:] * (1-a)
    signal *= np.clip(np.minimum(T, DURATION - T) / .25, 0, 1)
    return np.tanh(signal * 1.15)


def encode(audio, filename):
    # Feed raw 32-bit mono PCM through ffmpeg directly (no WAV source required).
    # Keep peaks below clipping threshold.
    audio = cyclical_blend(audio)
    peak = max(float(np.max(np.abs(audio))), 0.00001)
    audio = (audio / peak * .73).astype('<f4')
    dest = OUT / filename
    args = ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y',
            '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', 'pipe:0',
            '-codec:a', 'libvorbis' if dest.suffix == '.ogg' else 'libmp3lame',
            '-b:a', '80k' if dest.suffix == '.ogg' else '96k',
            str(dest)]
    subprocess.run(args, input=audio.tobytes(), check=True)
    print(f'{filename}: {dest.stat().st_size} bytes')


# Rain: dynamically filtered, seeded random texture + sparse drop taps.
rng = np.random.default_rng(20261214)
rain = .26 * smooth_noise(12, 3400) + .21 * smooth_noise(13, 420)
slow_gust = .75 + .12 * np.sin(2*np.pi*T/12) + .09 * np.sin(2*np.pi*T/5.3)
rain *= slow_gust
for onset in rng.uniform(.3, DURATION-.3, 380):
    i = int(onset*SR)
    L = min(int(.09*SR), N-i)
    u = np.arange(L)/SR
    rain[i:i+L] += rng.uniform(.02, .10) * rng.choice([-1, 1]) * np.exp(-u * rng.uniform(40,85)) * np.sin(2*np.pi*rng.uniform(550,2500)*u)
encode(rain, 'rain.mp3')

# Nature: leafy wind + distant brook + original synthetic short birdlike whistles.
nature = .20 * smooth_noise(21, 850) * (.8 + .15*np.sin(2*np.pi*T/8))
nature += .15 * smooth_noise(22, 3800) * (.7 + .25*np.sin(2*np.pi*T/4.5))
for start in [2.4,3.0,7.2,7.7,12.5,13.2,18.3,18.9,24.5,25.1,29.3]:
    L = int(.34*SR); i=int(start*SR); u=np.arange(L)/SR
    pitch = 1450 + 500*u + 180*np.sin(2*np.pi*5*u)
    phase = 2*np.pi*np.cumsum(pitch)/SR
    envelope = np.sin(np.pi*np.clip(u/.34,0,1))**2
    nature[i:i+L] += .11 * envelope*np.sin(phase)
encode(nature, 'nature.mp3')

# Piano: fully original 8-bar arpeggiated instrumental; generated additive piano-like timbre.
# Progression chosen for this procedural sound, not copied from a song/recording.
piano = np.zeros(N)
progression = [(60,64,67,71),(57,60,64,69),(65,69,72,76),(55,59,62,67),
               (62,65,69,72),(59,62,67,71),(60,64,67,72),(60,64,67,71)]
for bar, chord in enumerate(progression):
    base=bar*4
    for beat in range(8):
        midi = chord[[0,2,1,3,2,1,3,2][beat]] + (12 if beat in (3,6) else 0)
        freq=440 * 2**((midi-69)/12)
        piano += tone(freq, base+.5*beat, 1.28, .12 if beat%2 else .16,
                      harmonics=(1,.38,.16,.07,.03),decay=3.0)
    piano += tone(440 * 2**((chord[0]-81)/12), base, 3.6,.095,decay=2.5)
piano += .004 * smooth_noise(51, 1200)
encode(piano, 'piano.ogg')

# Lo-fi: original chord pad + simple bass + synthetic kick/snare/hi-hat (no samples).
lofi = .009 * smooth_noise(61, 1900)
lofi_prog=[(48,52,55,59),(45,48,52,57),(53,57,60,64),(50,53,57,60)]
for bar in range(8):
    chord=lofi_prog[bar%4]; base=bar*4
    for note in chord:
        freq = 440*2**((note-69)/12)
        lofi += tone(freq,base,3.8,.10, harmonics=(1,.19,.04),decay=.65)
    for beat in [0,1.5,2,3.5]:
        freq=440*2**((chord[0]-24-69)/12)
        lofi += tone(freq,base+beat,.54,.24,harmonics=(1,.09),decay=2.2)
    for b in range(8):
        i = int((base+b*.5)*SR); L=int(.065*SR); u=np.arange(L)/SR
        if b%4==0:
            lofi[i:i+L] += .24*np.exp(-u*51)*np.sin(2*np.pi*(78-35*u/.065)*u)
        elif b%4==2:
            r=np.random.default_rng(1000+bar*8+b).standard_normal(L)
            lofi[i:i+L] += .07*np.exp(-u*48)*r
        lofi[i:i+L] += .025*np.exp(-u*65)*np.random.default_rng(bar*10+b+20).standard_normal(L)
encode(lofi, 'lofi.mp3')
