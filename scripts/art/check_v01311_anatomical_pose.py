"""Compare both imported neutral skins independent of vertex ordering."""
from array import array
from pathlib import Path
import sys
from mathutils.kdtree import KDTree

root = Path(sys.argv[sys.argv.index("--") + 1])
def vertices(path):
    raw = array("f")
    raw.frombytes(path.read_bytes())
    if not raw or len(raw) % 3:
        raise ValueError(path)
    return list(zip(raw[::3], raw[1::3], raw[2::3]))
def tree(points):
    result = KDTree(len(points))
    for i, p in enumerate(points):
        result.insert(p, i)
    result.balance()
    return result
worst = 0.0
for surface in range(5):
    a, b = (vertices(root / f"{trial}-{surface}.v") for trial in range(2))
    if len(a) != len(b):
        raise ValueError(f"Surface {surface} changed vertex count")
    ta, tb = tree(a), tree(b)
    for p in a:
        worst = max(worst, tb.find(p)[2])
    for p in b:
        worst = max(worst, ta.find(p)[2])
print("V01311_ANATOMICAL_POSE_RESULT surfaces=5 max_distance_m=", worst)
if worst > 0.0001:
    raise SystemExit(1)
