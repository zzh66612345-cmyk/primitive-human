"""Check real Godot animation/morph CPU-skinned body/skirt triangles."""
from array import array
from pathlib import Path
import sys
from mathutils.bvhtree import BVHTree

def triples(path, code):
    data = array(code)
    data.frombytes(path.read_bytes())
    if len(data) % 3:
        raise ValueError(path)
    return list(zip(data[::3], data[1::3], data[2::3]))

root = Path(sys.argv[sys.argv.index("--") + 1])
faces = [triples(root / f"{surface}.ix", "i") for surface in (0, 2)]
if not all(faces):
    raise RuntimeError("Body or skirt triangles are missing")
failures = 0
for sample in range(97):
    vertices = [triples(root / f"{surface}-{sample:03d}.v", "f") for surface in (0, 2)]
    trees = [BVHTree.FromPolygons(v, f, all_triangles=True) for v, f in zip(vertices, faces)]
    pairs = trees[0].overlap(trees[1])
    if pairs:
        failures += 1
        print("V01311_GODOT_INTERSECTION", sample, "pairs", len(pairs))
print("V01311_GODOT_SKIRT_RESULT samples=97 samples_with_intersections=", failures)
if failures:
    sys.exit(1)
