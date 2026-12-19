"""Run under Blender; actual CPU-skinned triangles, not proxy collision spheres."""
from array import array
from pathlib import Path
import sys
from mathutils.bvhtree import BVHTree


def triples(path, typecode):
    data = array(typecode)
    data.frombytes(path.read_bytes())
    if len(data) % 3:
        raise ValueError(f"Invalid three-component array: {path}")
    return list(zip(data[::3], data[1::3], data[2::3]))


if __name__ == "__main__":
    root = Path(sys.argv[sys.argv.index("--") + 1])
    failures = 0
    poses = 0
    for sex in ("male", "female"):
        for stage in ("adult", "youth", "elder"):
            stem = root / f"{sex}-{stage}"
            indices = [triples(Path(f"{stem}-{surface}.ix"), "i") for surface in (0, 2)]
            assert all(indices), "Original leg and skirt geometry must be present"
            for n in range(49):
                vertices = [triples(Path(f"{stem}-{surface}-{n:02d}.v"), "f") for surface in (0, 2)]
                trees = [BVHTree.FromPolygons(v, i, all_triangles=True) for v, i in zip(vertices, indices)]
                intersecting = trees[0].overlap(trees[1])
                if intersecting:
                    failures += 1
                    print("FAIL", sex, stage, n, len(intersecting), "triangle pairs")
                poses += 1
            print("MESH_CHARACTER", sex, stage, "49 poses")
    print(f"MESH_CLIP_RESULT poses={poses} failures={failures}")
    if failures or poses != 294:
        sys.exit(1)
