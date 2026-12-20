"""Combine signed release inventories into a direct old-version -> current patch."""
import hashlib,json,pathlib,sys,zipfile
from delta import digest,files
from v01311_update_delta import verified_prior

def sha(b):return hashlib.sha256(b).hexdigest()

def build(base,prior,prior_index,target,target_index,out):
    a,b=json.loads(prior_index.read_bytes()),json.loads(target_index.read_bytes())
    assert a['base']==b['base']=='V0.13' and a['version'] in ('V0.13.6','V0.13.7','V0.13.8','V0.13.9') and b['version']=='V0.13.11'
    with zipfile.ZipFile(base) as z:
        paths=files(z,True)
        hashes={p:digest(z,item).hex() for p,item in paths.items()}
        for idx in (a,b):
            assert hashes.keys()<=idx['files'].keys()
        assert a['files'].keys()<=b['files'].keys(), 'Cannot remove resources in layered patch'
        old=verified_prior(prior,{p:h for p,h in a['files'].items() if hashes.get(p)!=h})
        new=verified_prior(target,{p:h for p,h in b['files'].items() if hashes.get(p)!=h})
        assert json.loads(old['updates/content.json'])['version']==a['version']
        assert json.loads(new['updates/content.json'])['version']==b['version']
        changes={p:(new[p] if p in new else z.read(paths[p])) for p,h in b['files'].items() if a['files'].get(p)!=h}
        assert {**a['files'],**{p:sha(v) for p,v in changes.items()}}==b['files']
        assert 'updates/content.json' in changes and len(changes)>1
        with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED) as output:
            for p,v in sorted(changes.items()):output.writestr(p,v)
        print('CROSS_DELTA_VERIFIED',a['version'],b['version'],len(changes),'entries',out.stat().st_size,'ZIP bytes')
        print('\n'.join(sorted(changes)))

if __name__=='__main__':build(*map(pathlib.Path,sys.argv[1:]))

