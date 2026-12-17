"""Download only pinned CC0 anatomy, morphs and tanned complexion maps."""
import gzip
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

out=Path(sys.argv[1])
out.mkdir(exist_ok=True,parents=True)

def download(url):
    return subprocess.check_output(['curl','--retry','3','-fsSL',url])

base='https://raw.githubusercontent.com/makehumancommunity/'
(out/'hm.obj').write_bytes(download(base+'makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/3dobjs/base.obj'))
for sex,pack,digest in [
        ('male','skins02','1613f1ef3afca53094511d26620ed7cf1d2dedc29ed3d384d60bdebe250698ae'),
        ('female','skins01','7495ab99287053bd19ff1636114e64b608994d9f7437fea6cc75ea387f96dba9')]:
    for group in ('african','asian','caucasian'):
        name=group+'-'+sex+'-young'
        data=download(base+'mpfb2/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data/targets/macrodetails/'+name+'.target.gz')
        (out/name).write_bytes(gzip.decompress(data))
    with tempfile.TemporaryFile() as tmp:
        tmp.write(download(f'https://files.makehumancommunity.org/asset_packs/{pack}/{pack}_cc0.zip'))
        tmp.seek(0)
        assert hashlib.file_digest(tmp,'sha256').hexdigest()==digest
        with zipfile.ZipFile(tmp) as z:
            texture=z.read(f'skins/toigo_light_skin_{sex}_bronze/young_lightskinned_{sex}_diffuse_Bronze.png')
            subprocess.run(['convert','-','-resize','2048x2048','-quality','93',out/(sex+'.jpg')],input=texture,check=True)
