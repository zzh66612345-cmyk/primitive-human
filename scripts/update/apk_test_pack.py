"""Build a disposable test ZIP from exact exported APK assets, without extracting paths."""
import pathlib, sys, zipfile
apk, output, script = map(pathlib.Path, sys.argv[1:])
with zipfile.ZipFile(apk) as a, zipfile.ZipFile(output,"w",compression=zipfile.ZIP_DEFLATED) as b:
    names=set()
    for info in a.infolist():
        if info.is_dir() or not info.filename.startswith("assets/"):
            continue
        name=info.filename[len("assets/"):]
        if not name or name.startswith("/") or "\\" in name or ".." in pathlib.PurePosixPath(name).parts or name in names:
            raise ValueError("Unsafe or duplicate APK asset path")
        names.add(name)
        b.writestr(name,a.read(info))
    if "project.binary" not in names or "updates/content.json" not in names:
        raise ValueError("APK has no expected exported project")
    b.writestr("v081_release_mount.gd",script.read_bytes())
