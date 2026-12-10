"""Reproducibly synthesize Dustfall's original UI and machinery audio.

No external samples or copyrighted recordings are used. Run with Python + NumPy.
48 kHz masters and 24 kHz mono upload copies are written under assets/audio.
"""
from pathlib import Path
import json
import math
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "audio"
MASTER_RATE = 48000
UPLOAD_RATE = 24000
RNG = np.random.default_rng(43027)


def envelope(n, attack=.012, release=.11, rate=MASTER_RATE):
    a = max(1, int(attack * rate))
    r = max(1, int(release * rate))
    result = np.ones(n)
    result[:a] *= np.linspace(0, 1, a)
    result[-r:] *= np.linspace(1, 0, r)
    return result


def tone(duration, start, end=None, harmonics=(1, .25, .08), noise=0, attack=.012, release=.11):
    n = int(duration * MASTER_RATE)
    t = np.arange(n) / MASTER_RATE
    if end is None:
        end = start
    phase = 2 * np.pi * (start * t + (end - start) * t * t / (2 * duration))
    signal = sum(amp * np.sin(phase * (i + 1)) for i, amp in enumerate(harmonics))
    if noise:
        white = RNG.standard_normal(n)
        filtered = np.convolve(white, np.ones(16) / 16, mode="same")
        signal += noise * filtered
    return signal * envelope(n, attack, release)


def motor_loop(tier):
    # All frequencies are integer multiples of 0.5 Hz. A 2 s clip loops cleanly.
    n = MASTER_RATE * 2
    t = np.arange(n) / MASTER_RATE
    base = [48, 56, 64, 72, 80, 92][tier]
    phase = 2 * np.pi * base * t
    signal = (.38 * np.sin(phase) + .25 * np.sin(phase * 2)
              + .13 * np.sin(phase * 4) + .055 * np.sin(phase * 8))
    signal *= 1 + .06 * np.sin(2 * np.pi * (2 + tier) * t)
    signal += .025 * np.sin(2 * np.pi * (base * 11) * t)
    return signal


def write(path, data, rate):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = np.asarray(data, dtype=np.float64)
    peak = float(np.max(np.abs(data)))
    if peak:
        data *= .64 / peak
    pcm = np.round(np.clip(data, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(rate)
        output.writeframes(pcm.tobytes())


def add(name, signal, loops=False):
    write(OUT / "master" / (name + ".wav"), signal, MASTER_RATE)
    # Exact 2:1 decimation after a short FIR low-pass. All synthesized content
    # is below 6 kHz, well within the upload copy's Nyquist limit.
    kernel = np.hamming(31)
    kernel /= kernel.sum()
    padded = np.pad(signal, (15, 15), mode="wrap" if loops else "constant")
    optimized = np.convolve(padded, kernel, mode="valid")[::2]
    write(OUT / "roblox_upload" / (name + ".wav"), optimized, UPLOAD_RATE)
    return {"name": name, "loop": loops,
            "master": f"assets/audio/master/{name}.wav",
            "upload": f"assets/audio/roblox_upload/{name}.wav",
            "robloxSoundId": "", "configured": False}


entries = []
for tier, name in enumerate(("MK1", "MK2", "MK3", "MK4", "MK5", "PRISMATIC")):
    entries.append(add(f"Vacuum_{name}_Motor_Loop", motor_loop(tier), True))

sounds = {
    "Vacuum_Suction_Start": (.24, 190, 410, .16),
    "Vacuum_Suction_Stop": (.28, 410, 140, .11),
    "Dust_Collect": (.12, 530, 760, .09),
    "Storage_Full": (.40, 430, 360, .04),
    "Dust_Sale": (.48, 380, 680, .06),
    "Coin_Reward": (.36, 580, 930, .02),
    "Level_Up": (.82, 440, 880, .04),
    "Equipment_Purchase": (.54, 340, 620, .05),
    "Construction_Pad": (.32, 245, 480, .08),
    "Construction_Assembly": (1.22, 87, 170, .26),
    "Base_Power_Up": (.95, 160, 480, .10),
    "Research_Terminal": (.47, 490, 710, .02),
    "Processing_Machinery": (1.8, 75, 75, .20),
    "Robot_Motor": (2.0, 104, 104, .11),
    "Robot_Charging": (2.0, 185, 185, .02),
    "Event_Warning": (.86, 210, 470, .08),
    "Meteor_Flight": (1.3, 730, 120, .26),
    "Meteor_Impact": (.95, 85, 46, .60),
    "Rare_Discovery": (1.0, 500, 940, .03),
    "Legendary_Announcement": (1.35, 185, 740, .06),
    "UI_Open": (.16, 480, 650, .01),
    "UI_Close": (.16, 650, 410, .01),
    "UI_Confirm": (.21, 510, 760, .01),
    "UI_Error": (.23, 270, 210, .01),
}
for name, (duration, start, end, noise) in sounds.items():
    entries.append(add(name, tone(duration, start, end, noise=noise,
                                  release=min(.28, duration * .34))))

(OUT / "AUDIO_MANIFEST.json").write_text(json.dumps({"license": "Original procedural Dustfall audio; no third-party samples", "assets": entries}, indent=2) + "\n")
print(f"Generated {len(entries)} original sounds in master and Roblox upload formats")
