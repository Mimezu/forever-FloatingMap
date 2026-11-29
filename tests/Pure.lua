-- lua5.1 tests/Pure.lua (from the addon's folder)
local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
local P = ns.P
local n = 0
local function eq(a, b, what)
    n = n + 1
    if type(a) == "number" and type(b) == "number" then
        assert(math.abs(a - b) < 1e-6, ("%s: %s ~= %s"):format(what, a, b))
    else
        assert(a == b, ("%s: %s ~= %s"):format(what, tostring(a), tostring(b)))
    end
end

-- Fill: defaults, and nonsense put right
local db = P.Fill(nil)
eq(db.on, true, "on by default")
eq(db.w, 760, "w"); eq(db.h, 500, "h"); eq(db.place, false, "no place")
eq(db.opacity, 1, "opacity"); eq(db.moving, 0.6, "moving")
db = P.Fill({ w = 10, h = 1e9, opacity = 0, moving = 5, place = { "CENTER", "CENTER", 0 / 0, 4 } })
eq(db.w, P.MIN_W, "w clamped up"); eq(db.h, 3000, "h clamped down")
eq(db.opacity, 0.2, "opacity floor"); eq(db.moving, 1, "moving ceiling")
eq(db.place, false, "NaN place dropped")
db = P.Fill({ on = false, place = { "TOPLEFT", "BOTTOMLEFT", 12, 300 } })
eq(db.on, false, "off kept"); eq(db.place[3], 12, "place kept")
eq(P.Fill({ opacity = "x" }).opacity, 0.2, "junk opacity")

-- the alpha wanted
eq(P.Target(0.8, 0.5, false, false), 0.8, "still")
eq(P.Target(0.8, 0.5, true, false), 0.4, "moving")
eq(P.Target(0.8, 0.5, true, true), 0.8, "moving, mouse on it")

-- easing
eq(P.Step(0, 1, 0.1, 5), 0.5, "half way")
eq(P.Step(0, 1, 1, 5), 1, "no overshoot")
eq(P.Step(0.3, 0.3, 0.016, 5), 0.3, "there")

-- the lines
eq(P.ValueAt(75, 150, 0.2, 1), 0.6, "middle")
eq(P.ValueAt(-20, 150, 0.2, 1), 0.2, "left of it")
eq(P.ValueAt(999, 150, 0.2, 1), 1, "right of it")
eq(P.Frac(0.6, 0.2, 1), 0.5, "frac")
eq(P.Frac(5, 0.2, 1), 1, "frac clamped")
eq(P.Percent(0.6), "60%", "percent")
eq(P.Percent(0.125), "13%", "percent rounds")

-- the card round the box, and back
local cw, ch = P.CardSize(760, 500)
eq(cw, 760 + 2 * P.PAD, "card w"); eq(ch, 500 + P.TOP + P.BARS + P.PAD, "card h")
local w, h = P.BoxSize(cw, ch)
eq(w, 760, "box w"); eq(h, 500, "box h")

print(("FloatingMap pure: %d checks ok"):format(n))
