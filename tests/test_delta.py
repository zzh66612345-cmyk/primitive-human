import importlib.util
import json
import pathlib
import tempfile
import unittest
import zipfile

path = pathlib.Path(__file__).resolve().parents[1] / "scripts/update/delta.py"
spec = importlib.util.spec_from_file_location("delta", path)
delta = importlib.util.module_from_spec(spec)
spec.loader.exec_module(delta)

class DeltaTests(unittest.TestCase):
    def test_exact_changed_files_and_reject_wrong_base_or_deletion(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            base, target, patch = (d/n for n in ("base.apk", "target.zip", "changed.zip"))
            def build(target_path, version, base_version, changed, removed=False, apk=False):
                prefix = "assets/" if apk else ""
                with zipfile.ZipFile(target_path, "w") as z:
                    z.writestr(prefix+"updates/content.json", json.dumps({"version":version,"base":base_version,"format":1}))
                    z.writestr(prefix+"src/map/quality.gdc", changed)
                    if not removed:
                        z.writestr(prefix+"assets/terrain.jpg", b"unchanged"*10000)
                    z.writestr(prefix+"src/update/updates.gdc", b"protected")
            build(base,"V0.8","V0.8",b"old",apk=True)
            build(target,"V0.8.1","V0.8",b"new")
            result = delta.make_delta(base,target,patch)
            self.assertEqual(result["changed"], ["src/map/quality.gdc","updates/content.json"])
            with zipfile.ZipFile(patch) as z:
                self.assertEqual(z.read("src/map/quality.gdc"),b"new")
                self.assertNotIn("assets/terrain.jpg",z.namelist())
            build(target,"V0.8.1","V0.7",b"new")
            with self.assertRaises(ValueError):
                delta.make_delta(base,target,patch)
            build(target,"V0.8.1","V0.8",b"new",removed=True)
            with self.assertRaises(ValueError):
                delta.make_delta(base,target,patch)

if __name__ == "__main__":
    unittest.main()
