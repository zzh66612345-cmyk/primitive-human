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

    def test_human_preview_resources_are_included_without_expanding_protected_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            for filename, version, prefix in (("base.apk","V0.12","assets/"),("target.zip","V0.12.8","")):
                with zipfile.ZipFile(root/filename,"w") as z:
                    z.writestr(prefix+"updates/content.json",json.dumps({"version":version,"base":"V0.12","format":1}))
                    z.writestr(prefix+"src/map/map_page.gdc",version)
                    if not prefix:
                        for name in ("human_model_natural.gdc","human_model_natural.gd.remap","human_model_a.gdc"):
                            z.writestr("src/people/"+name,b"model")
                        z.writestr("src/update/updates.gdc",b"protected")
            delta.make_delta(root/"base.apk",root/"target.zip",root/"patch.zip")
            with zipfile.ZipFile(root/"patch.zip") as z:
                self.assertEqual(set(z.namelist()),{"updates/content.json","src/map/map_page.gdc","src/people/human_model_natural.gdc","src/people/human_model_natural.gd.remap"})

    def test_incremental_index_reuses_previous_bytes_and_includes_reverted_resource(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            def bundle(filename, version, terrain, canopy, apk=False):
                prefix = "assets/" if apk else ""
                with zipfile.ZipFile(root / filename, "w") as archive:
                    archive.writestr(prefix + "updates/content.json",
                                     json.dumps({"version": version, "base": "V0.9", "format": 1}))
                    archive.writestr(prefix + "src/map/terrain.gdc", terrain)
                    archive.writestr(prefix + "assets/canopy.png", canopy)
            bundle("base.apk", "V0.9", b"initial terrain", b"old canopy", apk=True)
            bundle("first.zip", "V0.9.1", b"changed terrain", b"new canopy")
            bundle("second.zip", "V0.9.2", b"initial terrain", b"new canopy")
            delta.make_delta(root / "base.apk", root / "first.zip", root / "first-delta.zip", index=root / "index.json")
            delta.make_delta(root / "base.apk", root / "second.zip", root / "second-delta.zip",
                             previous=root / "index.json", incremental=root / "step.zip")
            with zipfile.ZipFile(root / "second-delta.zip") as archive:
                self.assertIn("assets/canopy.png", archive.namelist())
                self.assertNotIn("src/map/terrain.gdc", archive.namelist())
            with zipfile.ZipFile(root / "step.zip") as archive:
                self.assertEqual(archive.read("src/map/terrain.gdc"), b"initial terrain")
                self.assertNotIn("assets/canopy.png", archive.namelist())

if __name__ == "__main__":
    unittest.main()
