"""Made-up bars for recording the demo, which has no sound: the lines notch-bars gives, on a beat.

    NOTCH_BARS="python3 docs/demo/bars.py" notch
"""
import math, random, sys, time

rnd = random.Random(7)
level = [0.0] * 7
start = time.monotonic()
while True:
    t = time.monotonic() - start
    beat = max(0.0, math.sin(t * math.pi * 2 * 2.0)) ** 6  # 120 a minute
    for i in range(7):
        f = i / 6
        v = 0.35 + 0.25 * math.sin(t * (2.1 + i * 0.7) + i) + beat * (0.9 - 0.5 * f) + rnd.uniform(-0.12, 0.12)
        v = min(1.0, max(0.0, v))
        level[i] += (v - level[i]) * (0.6 if v > level[i] else 0.2)
    sys.stdout.write(";".join(str(round(x * 100)) for x in level) + ";\n")
    sys.stdout.flush()
    time.sleep(1 / 30)
