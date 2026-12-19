"""Compare sparse sole estimate with Godot CPU-skinned full surface samples."""
from array import array
from pathlib import Path
import re
import sys

log = Path(sys.argv[1])
root = Path(sys.argv[2])
samples = {}
for line in log.read_text().splitlines():
    m = re.fullmatch(r"SOLE_SAMPLE (\d+) sparse=([^ ]+) dense=([^ ]+)", line)
    if m:
        index = int(m.group(1))
        if index in samples:
            raise SystemExit("Duplicate sole sample")
        samples[index] = (float(m.group(2)), float(m.group(3)))
if set(samples) != set(range(97)):
    raise SystemExit("Missing or duplicate sole samples")
worst_sparse = 0.0
worst_dense = 0.0
for i in range(97):
    data = array("f")
    data.frombytes((root / f"0-{i:03d}.v").read_bytes())
    if not data or len(data) % 3:
        raise ValueError("Invalid full body vertex data")
    actual = min(data[1::3])
    sparse, dense = samples[i]
    worst_sparse = max(worst_sparse, abs(sparse - actual))
    worst_dense = max(worst_dense, abs(dense - actual))
print("V01311_FULL_SOLE_RESULT samples=97 max_sparse_error_m=", worst_sparse, "max_dense_error_m=", worst_dense)
if worst_sparse >= 0.002 or worst_dense >= 0.002:
    raise SystemExit(1)
