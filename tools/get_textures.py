# Downloads free (CC0) photo-scanned materials into textures/<name>/ for the game (see scripts/looks.gd):
#   python3 tools/get_textures.py              -> every set below that isn't there yet
#   python3 tools/get_textures.py --replace    -> every set below, replacing what's there (the stand-ins)
#   python3 tools/get_textures.py plaster      -> just that one (again)
#   python3 tools/get_textures.py rust ambientcg:Metal049A   -> a new one: name + where from
# Sources (both CC0, free for anything, no credit needed):
#   ambientcg:<AssetID>   https://ambientcg.com   (e.g. ambientcg:Plaster001)
#   polyhaven:<asset_id>  https://polyhaven.com   (e.g. polyhaven:painted_plaster_wall)
# Each set becomes albedo.jpg + normal.jpg + roughness.jpg at 1024 px (fine on the iPhone), plus small
# .import files telling Godot to compress them for the GPU and treat normal.jpg as a normal map.
import io, json, os, sys, urllib.parse, urllib.request, zipfile

SETS = {
    # name in the game : where it comes from          (if that id is gone: ambientCG's top search hit for the words)
    "plaster":       ("ambientcg:Plaster001",         "painted plaster"),   # walls (tinted by each room's paint)
    "linoleum":      ("ambientcg:Tiles101",           "linoleum"),          # school floor
    "ceiling_tiles": ("ambientcg:OfficeCeiling005",   "office ceiling"),    # ceiling
    "wood":          ("ambientcg:Wood049",            "wood"),              # cupboards, fences, library + gym floors
    "concrete":      ("ambientcg:Concrete034",        "concrete"),          # pillars, lab floor, playground
    "metal":         ("ambientcg:Metal032",           "painted metal"),     # lab ceiling
}
SIZE = "1K"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/normal_map=%d
mipmaps/generate=true
detect_3d/compress_to=0
"""
UA = {"User-Agent": "the-abyss-texture-fetcher"}


def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return r.read()


def from_ambientcg(asset):
    z = zipfile.ZipFile(io.BytesIO(fetch("https://ambientcg.com/get?file=%s_%s-JPG.zip" % (asset, SIZE))))
    out = {}
    for n in z.namelist():
        low = n.lower()
        for key, tag in [("albedo", "_color."), ("normal", "_normalgl."), ("roughness", "_roughness.")]:
            if tag in low and low.endswith(".jpg"):
                out[key] = z.read(n)
    return out


def from_polyhaven(asset):
    files = json.loads(fetch("https://api.polyhaven.com/files/" + asset))
    out = {}
    for key, tag in [("albedo", "Diffuse"), ("normal", "nor_gl"), ("roughness", "Rough")]:
        res = files.get(tag, {}).get(SIZE.lower(), {})
        if "jpg" in res:
            out[key] = fetch(res["jpg"]["url"])
    return out


def search_ambientcg(words):
    url = "https://ambientcg.com/api/v2/full_json?type=Material&sort=Popular&limit=1&q=" + urllib.parse.quote(words)
    found = json.loads(fetch(url)).get("foundAssets", [])
    return "ambientcg:" + found[0]["assetId"] if found else None


def get(name, source):
    kind, asset = source.split(":", 1)
    maps = from_ambientcg(asset) if kind == "ambientcg" else from_polyhaven(asset)
    if "albedo" not in maps:
        raise RuntimeError("no colour map in " + source)
    folder = os.path.join(ROOT, name)
    os.makedirs(folder, exist_ok=True)
    for key, data in maps.items():
        with open(os.path.join(folder, key + ".jpg"), "wb") as f:
            f.write(data)
        with open(os.path.join(folder, key + ".jpg.import"), "w") as f:
            f.write(IMPORT % (1 if key == "normal" else 0))
    with open(os.path.join(folder, "SOURCE.txt"), "w") as f:
        f.write("%s (CC0)\n" % source)
    print("%-14s <- %s  (%s)" % (name, source, ", ".join(sorted(maps))))


if __name__ == "__main__":
    args = sys.argv[1:]
    replace = "--replace" in args
    args = [a for a in args if a != "--replace"]
    if len(args) == 2 and ":" in args[1]:
        get(args[0], args[1])
    else:
        for name, (source, words) in SETS.items():
            if args and name not in args:
                continue
            if not args and not replace and os.path.exists(os.path.join(ROOT, name, "albedo.jpg")):
                continue
            try:
                get(name, source)
            except Exception as e:
                try:
                    hit = search_ambientcg(words)
                    print("%s: %s didn't work (%s), trying %s" % (name, source, e, hit))
                    get(name, hit)
                except Exception as e2:
                    print("%s: couldn't get it (%s) - keeping the one that's there" % (name, e2))
    print("now run:  make import")
