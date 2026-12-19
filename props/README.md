# Props

Real furniture models the game uses instead of its coloured blocks (see `scripts/looks.gd`).
Made in Meshy, saved as `models/props/<name>.glb` on the Mac, then shrunk into this folder with:

    python3 tools/build_prop.py <name>            # -> props/<name>.glb, used in every chapter
    python3 tools/build_prop.py library-shelf     # -> props/library/shelf.glb, only in the library

Names the game looks for: table, chair, cupboard, fence, shelf, crates, tree, swings, slide, hedge,
button, door, exit-door, lamp, toy (or toy1 ... toy6).
