import math, struct, sys, os
out = sys.argv[1]
def tga(path, size, alpha):
    w = h = size
    hdr = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)  # bottom-left origin
    px = bytearray()
    for row in range(h):
        y = h - 1 - row  # image y from top
        for x in range(w):
            a = max(0.0, min(1.0, alpha(x + 0.5, y + 0.5)))
            px += bytes((255, 255, 255, int(a * 255 + 0.5)))
    open(path, 'wb').write(hdr + px)
S = 64
# disc: white circle, antialiased edge
tga(os.path.join(out, 'disc.tga'), S, lambda x, y: S/2 - math.hypot(x - S/2, y - S/2) + 0.5)
# corner: top-left inverse corner (white outside the quarter circle centred at the bottom-right)
tga(os.path.join(out, 'corner.tga'), S, lambda x, y: math.hypot(x - S, y - S) - S + 0.5)
# shadow: soft blob, 9-slice source (corners = quarters, edges = the middle line)
def sh(x, y):
    d = math.hypot(x - S/2, y - S/2) / (S/2)   # 0 centre .. 1 edge
    t = max(0.0, min(1.0, (d - 0.25) / 0.75))
    return (1 - t) ** 2.2
tga(os.path.join(out, 'shadow.tga'), S, sh)
