"""Build Travel/Data/DungeonFloors.lua: where the floor is, on DungeonNav's plan of each dungeon.

DungeonNav draws each dungeon from the game's own pictures of its rooms (each WMO group's minimap
texture, a file ID): the floor drawn, everything else see-through. This reads those pictures from the
user's own WoW Forever install (read only, CascLib), lays each one exactly where DungeonNav lays it
(its tile rectangle, the plan's quarter turns in its texture corners, the room's own angle round the
tile's middle), and samples their opacity on a grid per floor: a cell is floor where enough of it is
opaque. The outdoor ground round some dungeons (DungeonNav's terrain pictures) is layer 0.
Per dungeon: the cell size in plan pixels, the grid's size, and per layer its rows as runs (empty,
floor, empty, floor...).

Run from the addon folder:  python tools/dungeon_floors.py [libCascLib.dll]
  PREVIEW=<instance>|all: also C:/games/WowHelper/work/dungeon-floors/preview/<instance>.png, the plan
  as DungeonNav draws it with the floor cells found dotted over it (a colour per floor, grey the ground).
Needs: libCascLib.dll (github.com/ladislav-zezula/CascLib; a copy in C:/games/WowHelper/work/dungeon-floors),
Pillow, lua5.1 (to read DungeonNav/Data.lua). Pictures are cached in C:/games/WowHelper/work/dungeon-floors/tiles.
Regenerate after a DungeonNav update (each dungeon keeps the plan's size: a mismatch is ignored in game).
"""
import ctypes, io, json, math, os, subprocess, sys
from ctypes import wintypes
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.dirname(HERE)
GAME_ROOT = os.path.abspath(os.path.join(ADDON, "..", "..", "..", ".."))   # ...\World of Warcraft
PRODUCT = "wowf"
NAV_DATA = os.path.join(ADDON, "..", "DungeonNav", "Data.lua")
WORK = r"C:\games\WowHelper\work\dungeon-floors"
DLL = sys.argv[1] if len(sys.argv) > 1 else os.path.join(WORK, "libCascLib.dll")
OUT = os.path.join(ADDON, "Travel", "Data", "DungeonFloors.lua")
LUA = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Programs", "Lua51Aliases", "lua5.1.exe")

CELL = 3          # yd, at the least (Travel/Corridors.lua)
MAX_CELLS = 400   # cells across the rooms, at most (bigger: the cells grow past CELL yards)
SAMPLES = 3       # samples a side in each cell
FLOOR = 0.34      # the share of a cell's samples that must be opaque
OPAQUE = 128      # alpha

LUA_TO_JSON = r'''
dofile(arg[1])
local function enc(v)
  local t = type(v)
  if t == "table" then
    if #v > 0 or next(v) == nil then
      local p = {} for i, x in ipairs(v) do p[i] = enc(x) end return "[" .. table.concat(p, ",") .. "]"
    end
    local p = {} for k, x in pairs(v) do p[#p + 1] = string.format("%q", tostring(k)) .. ":" .. enc(x) end
    return "{" .. table.concat(p, ",") .. "}"
  elseif t == "string" then return string.format("%q", v)
  elseif t == "boolean" then return tostring(v)
  else return string.format("%.17g", v) end
end
io.write(enc(DungeonNavData))
'''


def load_nav():
    os.makedirs(WORK, exist_ok=True)
    script = os.path.join(WORK, "_dump.lua")
    open(script, "w").write(LUA_TO_JSON)
    out = subprocess.run([LUA, script, NAV_DATA], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


class Casc:
    def __init__(self):
        c = ctypes.WinDLL(DLL)
        c.CascOpenStorage.argtypes = [ctypes.c_char_p, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
        c.CascOpenStorage.restype = ctypes.c_bool
        c.CascOpenFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
        c.CascOpenFile.restype = ctypes.c_bool
        c.CascGetFileSize64.argtypes = [wintypes.HANDLE, ctypes.POINTER(ctypes.c_ulonglong)]
        c.CascReadFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD)]
        c.CascCloseFile.argtypes = [wintypes.HANDLE]
        self.c, self.st = c, wintypes.HANDLE()
        if not c.CascOpenStorage((GAME_ROOT + "*" + PRODUCT).encode("mbcs"), 0xFFFFFFFF, ctypes.byref(self.st)):
            raise SystemExit("Could not open the game storage (error %d)" % ctypes.GetLastError())

    def read(self, fid):
        h = wintypes.HANDLE()
        if not self.c.CascOpenFile(self.st, ctypes.c_void_p(fid), 0xFFFFFFFF, 3, ctypes.byref(h)):
            return None
        size = ctypes.c_ulonglong()
        self.c.CascGetFileSize64(h, ctypes.byref(size))
        buf = ctypes.create_string_buffer(size.value)
        got = wintypes.DWORD()
        self.c.CascReadFile(h, buf, size.value, ctypes.byref(got))
        self.c.CascCloseFile(h)
        return buf.raw[:got.value]


_casc = None
_images = {}
missing = []


def picture(fid):
    """The picture (RGBA), cached on disk as PNG; None if the game hasn't got it."""
    global _casc
    if fid in _images:
        return _images[fid]
    path = os.path.join(WORK, "tiles", "%d.png" % fid)
    img = None
    if os.path.exists(path):
        img = Image.open(path).convert("RGBA")
    else:
        _casc = _casc or Casc()
        data = _casc.read(fid)
        if data:
            try:
                img = Image.open(io.BytesIO(data)).convert("RGBA")
                os.makedirs(os.path.dirname(path), exist_ok=True)
                img.save(path)
            except Exception as e:
                print("  could not read", fid, e)
        if img is None:
            missing.append(fid)
    _images[fid] = img
    return img


CORNERS = [(0, 0), (1, 0), (1, 1), (0, 1)]


def tex_corners(q):
    """DungeonNav's RotatedCoords: the texture corner at the tile's UL, UR, LR, LL."""
    return [CORNERS[(i - q) % 4] for i in range(4)]


def scale(m):
    t = m["w2p"]
    return math.sqrt(abs(t[0] * t[4] - t[1] * t[3]))


def bounds(m):
    """The rooms' extent on the plan (the outdoor ground round them left out): x0, y0, x1, y1."""
    x0 = y0 = float("inf")
    x1 = y1 = float("-inf")
    for g in m.get("groups") or []:
        for t in g.get("tiles") or []:
            r = math.hypot(t[3], t[4]) / 2 if g.get("r") else 0
            cx, cy = t[1] + t[3] / 2, t[2] + t[4] / 2
            hw, hh = max(t[3] / 2, r), max(t[4] / 2, r)
            x0, y0, x1, y1 = min(x0, cx - hw), min(y0, cy - hh), max(x1, cx + hw), max(y1, cy + hh)
    return max(0, x0), max(0, y0), min(m["w"], x1), min(m["h"], y1)


def grid(m):
    """The grid over the rooms: cell size (plan px), its top left (ox, oy), W, H"""
    x0, y0, x1, y1 = bounds(m)
    size = max(CELL * scale(m), max(x1 - x0, y1 - y0) / MAX_CELLS)
    ox, oy = math.floor(x0 / size) * size, math.floor(y0 / size) * size
    return size, ox, oy, math.ceil((x1 - ox) / size), math.ceil((y1 - oy) / size)


def pieces(m):
    """Every picture as DungeonNav lays it: (fid, left, top, w, h, quarter turns, angle, layers);
    layer 0 is the outdoor ground (terrain), the others DungeonNav's floors."""
    q = m.get("q") or 0
    for g in m.get("groups") or []:
        for tile in g.get("tiles") or []:
            yield int(tile[0]), tile[1], tile[2], tile[3], tile[4], q, g.get("r"), g.get("levels") or [1]
    for tile in m.get("terrain") or []:
        yield int(tile[0]), tile[1], tile[2], tile[3] + 0.6, tile[3] + 0.6, 0, None, [0]


def sampler(img, left, top, w, h, q, angle):
    """A function plan (x, y) -> the picture's pixel there (RGBA), or None off it."""
    aw, ah = img.size
    px = img.load()
    ul, ur, lr, ll = tex_corners(q)
    cx, cy = left + w / 2, top + h / 2
    co, si = math.cos(math.radians(angle or 0)), math.sin(math.radians(angle or 0))

    def at(x, y):
        dx, dy = x - cx, y - cy
        lx, ly = cx + dx * co + dy * si, cy - dx * si + dy * co     # (back through the room's turn)
        s, t = (lx - left) / w, (ly - top) / h
        if not (0 <= s < 1 and 0 <= t < 1):
            return None
        u = ul[0] * (1 - s) * (1 - t) + ur[0] * s * (1 - t) + ll[0] * (1 - s) * t + lr[0] * s * t
        v = ul[1] * (1 - s) * (1 - t) + ur[1] * s * (1 - t) + ll[1] * (1 - s) * t + lr[1] * s * t
        return px[min(aw - 1, int(u * aw)), min(ah - 1, int(v * ah))]
    return at


def build(m):
    size, ox, oy, W, H = grid(m)
    floors = max(1, len(m.get("levels") or []))
    hits = {}           # (layer, gx, gy) -> opaque samples
    step = size / SAMPLES
    for fid, left, top, w, h, q, angle, layers in pieces(m):
        img = picture(fid)
        if img is None:
            continue
        at = sampler(img, left, top, w, h, q, angle)
        cx, cy = left + w / 2, top + h / 2
        reach = math.hypot(w, h) / 2
        for gx in range(max(0, int((cx - reach - ox) / size)), min(W, int((cx + reach - ox) / size) + 1)):
            for gy in range(max(0, int((cy - reach - oy) / size)), min(H, int((cy + reach - oy) / size) + 1)):
                n = 0
                for i in range(SAMPLES):
                    for j in range(SAMPLES):
                        c = at(ox + gx * size + (i + 0.5) * step, oy + gy * size + (j + 0.5) * step)
                        if c is not None and c[3] >= OPAQUE:
                            n += 1
                if n:
                    for f in layers:
                        k = (f, gx, gy)
                        hits[k] = max(hits.get(k, 0), n)
    need = FLOOR * SAMPLES * SAMPLES
    rows = {}
    for f in range(0, floors + 1):
        out = []
        for gy in range(H):
            runs, cur, n = [], False, 0
            for gx in range(W):
                on = hits.get((f, gx, gy), 0) >= need
                if on != cur:
                    runs.append(n)
                    cur, n = on, 0
                n += 1
            if cur:
                runs.append(n)
            out.append(" ".join(str(r) for r in runs) if any(runs[1::2]) else "")
        while out and out[-1] == "":
            out.pop()
        if out or f > 0:
            rows[f] = out
    return size, ox, oy, W, H, rows


def preview(m, size, ox, oy, rows, path):
    """The plan as DungeonNav draws it (every floor), the floor cells found dotted over it."""
    W, H = int(m["w"]), int(m["h"])
    img = Image.new("RGBA", (W, H), (20, 20, 24, 255))
    pix = img.load()
    for fid, left, top, w, h, q, angle, layers in pieces(m):
        pic = picture(fid)
        if pic is None:
            continue
        at = sampler(pic, left, top, w, h, q, angle)
        reach = math.hypot(w, h) / 2
        cx, cy = left + w / 2, top + h / 2
        for y in range(max(0, int(cy - reach)), min(H, int(cy + reach) + 1)):
            for x in range(max(0, int(cx - reach)), min(W, int(cx + reach) + 1)):
                c = at(x + 0.5, y + 0.5)
                if c and c[3] >= OPAQUE:
                    pix[x, y] = (c[0], c[1], c[2], 255)
    o = img.load()
    colours = [(150, 150, 150), (255, 70, 50), (50, 200, 255), (255, 220, 50), (110, 255, 110), (255, 110, 255), (255, 160, 50), (200, 200, 255)]
    for f, rr in rows.items():
        col = colours[f % len(colours)] + (255,)
        for gy, row in enumerate(rr):
            gx, on = 0, False
            for r in (int(v) for v in row.split()):
                if on:
                    for c in range(gx, gx + r):
                        # (a dot in the cell's middle, offset per floor so floors over one another show)
                        x, y = int(ox + (c + 0.5) * size) + f, int(oy + (gy + 0.5) * size) + f
                        if 0 <= x < W and 0 <= y < H:
                            o[x, y] = col
                gx, on = gx + r, not on
    img.save(path)


def main():
    nav = load_nav()
    lines = [
        "-- Generated by tools/dungeon_floors.py from DungeonNav's data and the game's own room pictures:",
        "-- do not edit. Where the floor is on DungeonNav's plan of each dungeon (Travel/Corridors.lua):",
        "--   [instance] = { w, h (the plan's size), cell (plan px), ox, oy (the grid's top left, plan px), W, H (cells),",
        "--     floors = { [floor] = { row, ... } } }",
        "--   floor 0: the outdoor ground round it (its terrain pictures), under every floor",
        "--   a row: runs of cells, empty then floor then empty... (\"\": none)",
        "local _, ns = ...",
        "",
        "ns.DungeonFloors = {",
    ]
    total = 0
    for key in sorted(nav, key=lambda k: int(k)):
        m = nav[key]
        if m.get("stub") or not m.get("groups") or not m.get("w2p"):
            continue
        size, ox, oy, W, H, rows = build(m)
        count = lambda f: sum(sum(int(r) for r in row.split()[1::2]) for row in rows.get(f, []) if row)
        cells = sum(count(f) for f in rows if f > 0)
        total += cells
        print("%5s %-30s %3dx%-3d cells of %.1f yd, %d floors, %6d floor cells, %6d ground" % (
            key, m.get("name", "?"), W, H, size / scale(m), len([f for f in rows if f > 0]), cells, count(0)))
        if os.environ.get("PREVIEW") in (key, "all"):
            os.makedirs(os.path.join(WORK, "preview"), exist_ok=True)
            preview(m, size, ox, oy, rows, os.path.join(WORK, "preview", "%s.png" % key))
        lines.append("\t[%s] = { w = %s, h = %s, cell = %.4f, ox = %.4f, oy = %.4f, W = %d, H = %d, floors = {" % (
            key, m["w"], m["h"], size, ox, oy, W, H))
        for f in sorted(rows):
            lines.append("\t\t[%d] = { %s }," % (f, ", ".join('"%s"' % r for r in rows[f])))
        lines.append("\t} },")
    lines.append("}")
    open(OUT, "w", newline="\n").write("\n".join(lines) + "\n")
    print("wrote", OUT, os.path.getsize(OUT), "bytes,", total, "floor cells")
    if missing:
        print("pictures the game hasn't got:", len(missing), missing[:10])


if __name__ == "__main__":
    main()
