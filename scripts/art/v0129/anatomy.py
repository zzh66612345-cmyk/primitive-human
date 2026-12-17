"""Read MakeHuman hm08 body and morphs without exporting helpers."""
import numpy as np
from pathlib import Path

def shape(path,sex):
    v, faces, tex, uv, groups = [], [], [], [], {}
    for line in (Path(path)/"hm.obj").read_text().splitlines():
        row=line.split()
        if not row: continue
        if row[0]=="v": v.append(row[1:4])
        if row[0]=="vt": tex.append(row[1:3])
        if row[0]=="g": group=row[1]
        if row[0]=="f":
            ids=[int(r.split('/')[0])-1 for r in row[1:]]
            groups.setdefault(group,set()).update(ids)
            if group=='body':
                faces.append(ids)
                uv.append([int(r.split('/')[1])-1 for r in row[1:]])
    v=np.array(v,float)
    for name,factor in zip(['caucasian','asian','african'],[.52,.27,.21] if sex=='male' else [.4,.4,.2]):
        target=np.loadtxt(Path(path)/(name+'-'+sex+'-young'))
        v[target[:,0].astype(int)] += factor*target[:,1:]
    body=v[list(groups['body'])]
    v[:,1]-=body[:,1].min()
    v*= (1.72 if sex=='male' else 1.60)/np.ptp(body[:,1])
    return v,faces,np.array(tex,float)[np.array(uv)],groups

