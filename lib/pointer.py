"""Pointer paths for `glide`: where the pointer goes between two points, and when.

    pointer.py X0 Y0 X1 Y1 [SECONDS] [TARGET_WIDTH]

Prints vncdo commands (`move X Y pause S ...`) in recorded pixels. Settings come from the
environment: SCALE, SCREEN_W, SCREEN_H, POINTER_SPEED (1), POINTER_ARC (1), POINTER_OVERSHOOT (1), SEED.

The path's shape, its Fitts's-law timing and its overshoot are ported from ghost-cursor
(https://github.com/Xetera/ghost-cursor), under its MIT licence:

    Copyright (c) 2021 Xetera

    Permission is hereby granted, free of charge, to any person obtaining a copy of this
    software and associated documentation files (the "Software"), to deal in the Software
    without restriction, including without limitation the rights to use, copy, modify, merge,
    publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons
    to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or
    substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
    INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
    PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
    FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
    OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
    DEALINGS IN THE SOFTWARE.

What differs from ghost-cursor: the randomness is seeded from the move itself, so a scene moves
the same way on every run; the pointer is paced like a reaching hand (minimum jerk along the
curve's length) rather than sent as fast as possible; and the knobs below.
"""
import math
import os
import random
import sys

FPS = 60
MIN_SPREAD, MAX_SPREAD = 2, 200  # ghost-cursor's bend, before POINTER_ARC
OVERSHOOT_AT = 500               # ghost-cursor: overshoot moves longer than this...
OVERSHOOT_RADIUS = 120           # ...landing within this of the target
OVERSHOOT_SPREAD = 10            # ...and coming back on an almost straight curve


def env(name, default):
    try:
        return float(os.environ.get(name, default))
    except ValueError:
        return default


def anchors(rng, a, b, spread):
    """ghost-cursor's generateBezierAnchors: two control points off to one side of the line."""
    side = 1 if rng.random() < .5 else -1

    def one():
        t = rng.random()
        mid = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
        dx, dy = mid[0] - a[0], mid[1] - a[1]
        m = math.hypot(dx, dy) or 1
        nx, ny = dy / m * spread * side, -dx / m * spread * side  # perpendicular, spread long
        u = rng.random()
        return (mid[0] + nx * u, mid[1] + ny * u)

    return sorted([one(), one()])


def bezier(p, t):
    s = 1 - t
    return tuple(s**3 * p[0][i] + 3 * s * s * t * p[1][i] + 3 * s * t * t * p[2][i] + t**3 * p[3][i] for i in (0, 1))


def leg(rng, a, b, spread, seconds):
    """Points along one curve, every 1/FPS s, paced like a reaching hand."""
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    if spread is None:
        spread = min(max(L, MIN_SPREAD), MAX_SPREAD) * env("POINTER_ARC", 1) * .35
    curve = [a, *anchors(rng, a, b, spread), b]
    # Even steps along the curve's length, so the pacing below is the pointer's real speed.
    table = [bezier(curve, i / 200) for i in range(201)]
    dist = [0.0]
    for p, q in zip(table, table[1:]):
        dist.append(dist[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
    total = dist[-1] or 1
    n = max(3, round(seconds * FPS))
    out, j = [], 0
    for i in range(1, n + 1):
        u = (i / n) ** .85                        # the peak speed comes a little early
        e = u**3 * (10 - 15 * u + 6 * u * u)      # minimum jerk
        want = e * total
        while j < 199 and dist[j + 1] < want:
            j += 1
        f = (want - dist[j]) / ((dist[j + 1] - dist[j]) or 1)
        p, q = table[j], table[j + 1]
        out.append((p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f))
    return out


def fitts(distance, width):
    """Seconds for a move: Fitts's law, as in ghost-cursor (index of difficulty log2(D/W + 1))."""
    return .12 + .11 * math.log2(distance / max(width, 1) + 1)


def main():
    x0, y0, x1, y1 = map(float, sys.argv[1:5])
    seconds = float(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5] else None
    width = float(sys.argv[6]) if len(sys.argv) > 6 and sys.argv[6] else 100
    scale = env("SCALE", 2)
    speed = env("POINTER_SPEED", 1) or 1
    rng = random.Random(f"{x0:.0f},{y0:.0f},{x1:.0f},{y1:.0f},{os.environ.get('SEED', '')}")
    a, b = (x0, y0), (x1, y1)
    L = math.hypot(x1 - x0, y1 - y0)
    if L < 2:
        print(f"move {round(x1 * scale)} {round(y1 * scale)}")
        return
    total = seconds if seconds is not None else fitts(L, width) / speed
    points = []
    if env("POINTER_OVERSHOOT", 1) and L > OVERSHOOT_AT * .5:
        # Past the target and back, as ghost-cursor does for long moves (radius scaled to the move).
        r = min(OVERSHOOT_RADIUS, L * .08) * math.sqrt(rng.random())
        ang = math.atan2(y1 - y0, x1 - x0) + (rng.random() - .5) * 1.2  # mostly onward, not sideways
        over = (x1 + r * math.cos(ang), y1 + r * math.sin(ang))
        points += leg(rng, a, over, None, total * .8)
        points += leg(rng, over, b, OVERSHOOT_SPREAD * .3, max(.12, total * .3))
    else:
        points += leg(rng, a, b, None, total)
    # On the screen, as ghost-cursor keeps it (vncdo stalls on a point off the screen).
    w, h = env("SCREEN_W", 1e9), env("SCREEN_H", 1e9)
    points = [(min(max(x, 0), w - 1), min(max(y, 0), h - 1)) for x, y in points]
    print(" ".join(f"move {round(x * scale)} {round(y * scale)} pause {1 / FPS:.4f}" for x, y in points))


if __name__ == "__main__":
    main()
