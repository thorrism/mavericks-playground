# Paints every phrase the game scrawls on the walls as a picture: finger-painted in blood, with drips.
#   python3 tools/make_wall_words.py        (needs Pillow + numpy: pip install pillow numpy)
# Reads the words from scripts/kinder.gd (WALL_WORDS and each theme's "words"), writes
# textures/words/<words>.png. Change a phrase in kinder.gd -> run this again. A phrase with no
# picture still shows, as plain text.
import zlib
import os, re
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
OUT = os.path.join(ROOT, "textures", "words")
FONT = os.path.join(ROOT, "fonts", "RockSalt-Regular.ttf")


def slug(words):
    return re.sub(r"[^a-z0-9]+", "-", words.lower()).strip("-")


def phrases():
    src = open(os.path.join(ROOT, "scripts", "kinder.gd")).read()
    found = []
    for block in re.findall(r'"words": \[(.*?)\]', src) + re.findall(r"WALL_WORDS: Array\[String\] = \[(.*?)\]", src):
        found += re.findall(r'"([^"]+)"', block)
    found.append("hide")   # scratched inside the cupboards
    return sorted(set(found))


def noise(w, h, scale, rng):
    n = rng.standard_normal((h // scale + 2, w // scale + 2))
    img = Image.fromarray(((n - n.min()) / (n.max() - n.min()) * 255).astype(np.uint8))
    return np.asarray(img.resize((w, h), Image.BICUBIC)) / 255.0


def paint(words):
    rng = np.random.default_rng(zlib.crc32(words.encode()))   # same drips every run
    size = 150 if len(words) < 6 else 96
    font = ImageFont.truetype(FONT, size)
    box = font.getbbox(words)
    pad = 40
    w, h = box[2] - box[0] + pad * 2, box[3] - box[1] + pad * 2 + 220   # room for drips below
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    d.text((pad - box[0], pad - box[1]), words, font=font, fill=255)
    m = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.5))).astype(float) / 255.0
    # drips: from the bottom of some strokes, running down, thinning out
    drips = Image.new("L", (w, h), 0)
    dd = ImageDraw.Draw(drips)
    cols = np.where(m.max(axis=0) > 0.5)[0]
    for x in rng.choice(cols, size=min(len(cols), 3 + len(words) // 2), replace=False):
        y0 = int(np.where(m[:, x] > 0.5)[0].max())
        length = rng.uniform(30, 200)
        width = rng.uniform(4, 9)
        for y in range(y0, int(y0 + length), 2):
            t = (y - y0) / length
            ww = width * (1 - 0.6 * t)
            dd.ellipse([x - ww / 2, y, x + ww / 2, y + 3], fill=255)
        dd.ellipse([x - width * 0.7, y0 + length - width * 0.7, x + width * 0.7, y0 + length + width * 0.7], fill=255)
    m = np.maximum(m, np.asarray(drips.filter(ImageFilter.GaussianBlur(1))) / 255.0)
    # finger-painted: patchy, thin where the finger ran dry
    grain = noise(w, h, 5, rng) * 0.5 + noise(w, h, 20, rng) * 0.5
    alpha = np.clip(m * (0.55 + 0.6 * grain), 0, 1)
    alpha[m < 0.05] = 0
    t = np.clip(m * grain, 0, 1)[..., None]
    colour = np.array([125, 12, 12])[None, None, :] * (1 - t) + np.array([62, 4, 4])[None, None, :] * t
    rgba = np.dstack([colour, alpha * 255]).astype(np.uint8)
    img = Image.fromarray(rgba, "RGBA")
    ys, xs = np.where(alpha > 0.02)
    img = img.crop((max(0, xs.min() - 4), max(0, ys.min() - 4), xs.max() + 5, ys.max() + 5))
    img.save(os.path.join(OUT, slug(words) + ".png"))
    return img.size


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for p in phrases():
        print("%-32s %s" % (p, paint(p)))
