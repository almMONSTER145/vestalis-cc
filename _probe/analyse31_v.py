import re, statistics

path = r"C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt"

shots = {}
scores = []
for line in open(path, encoding='utf-8', errors='replace'):
    if 'T30 shot' not in line and 'T30 score' not in line:
        continue
    m = re.search(r'T30 shot (\d+) .*?v=([\d.]+)', line)
    if m:
        shots[int(m.group(1))] = float(m.group(2))
        continue
    m = re.search(r'T30 score (\d+) lead_err=([\d.]+).*?range=([\d.]+)', line)
    if m:
        n = int(m.group(1))
        if n in shots:
            scores.append((shots[n], float(m.group(2)), float(m.group(3))))

print("scored:", len(scores))
bins = [(0, 0.10), (0.10, 0.15), (0.15, 0.20), (0.20, 0.24), (0.24, 0.30), (0.30, 99)]
print(f"{'v bin':>14} {'n':>4} {'median':>7} {'mean':>7} {'>1.0':>6}")
for lo, hi in bins:
    g = [(e, r) for v, e, r in scores if lo <= v < hi]
    if not g:
        print(f"{lo:.2f}-{hi:.2f}".rjust(14), 0)
        continue
    errs = [e for e, _ in g]
    print(f"{lo:.2f}-{hi:.2f}".rjust(14), len(g),
          f"{statistics.median(errs):7.2f}", f"{statistics.mean(errs):7.2f}",
          f"{sum(1 for e in errs if e > 1.0):6d}")
print()
for thr in (0.10, 0.13, 0.15, 0.18, 0.20):
    g = [e for v, e, _ in scores if v < thr]
    h = [e for v, e, _ in scores if v >= thr]
    if g and h:
        print(f"thr={thr:.2f}: below n={len(g):3d} med={statistics.median(g):5.2f} "
              f"| above n={len(h):3d} med={statistics.median(h):5.2f}")
print()
# error vs range, for the subset above the collapse threshold
for lo, hi in [(0, 20), (20, 40), (40, 60), (60, 999)]:
    g = [e for v, e, r in scores if v >= 0.10 and lo <= r < hi]
    if g:
        print(f"range {lo:3d}-{hi:3d}: n={len(g):3d} med={statistics.median(g):5.2f} mean={statistics.mean(g):5.2f}")
