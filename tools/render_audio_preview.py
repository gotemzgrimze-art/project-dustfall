"""Render genuine waveform strips from the produced upload WAV files."""
from pathlib import Path
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
names = ["Vacuum_MK1_Motor_Loop", "Vacuum_MK3_Motor_Loop", "Vacuum_MK5_Motor_Loop",
         "Vacuum_PRISMATIC_Motor_Loop", "Dust_Sale", "Level_Up",
         "Construction_Assembly", "Legendary_Announcement"]
image = Image.new("RGB", (1600, 920), (11, 19, 32))
draw = ImageDraw.Draw(image)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 22)
except OSError:
    font = ImageFont.load_default()
draw.text((48, 25), "PROJECT DUSTFALL / ORIGINAL AUDIO WAVEFORMS", fill=(232, 237, 240), font=font)
for row, name in enumerate(names):
    path = root / "assets/audio/roblox_upload" / (name + ".wav")
    with wave.open(str(path), "rb") as source:
        pcm = np.frombuffer(source.readframes(source.getnframes()), dtype="<i2").astype(float) / 32768
    left, top, width, height = 48, 88 + row * 100, 1504, 78
    draw.rounded_rectangle((left, top, left + width, top + height), radius=10, fill=(23, 36, 53))
    draw.text((left + 16, top + 9), name.replace("_", " ").upper(), fill=(246, 184, 93), font=font)
    samples = pcm[np.linspace(0, len(pcm) - 1, width - 34).astype(int)]
    baseline = top + 55
    for x, amplitude in enumerate(samples):
        h = int(abs(amplitude) * 19)
        draw.line((left + 17 + x, baseline - h, left + 17 + x, baseline + h), fill=(93, 212, 208))
image.save(root / "assets/audio/Audio_Waveform_Preview.png")
print("Rendered assets/audio/Audio_Waveform_Preview.png from actual WAV data")
