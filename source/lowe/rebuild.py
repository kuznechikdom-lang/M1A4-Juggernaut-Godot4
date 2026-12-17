"""Run in a separate build directory with sculta and bonedry on PATH."""
import json,subprocess,sys,time
from pathlib import Path
from collections import Counter
import pack
def run(*args, out=None):
    task=subprocess.run(args,stdout=subprocess.PIPE,check=True)
    if out:
        Path(out).write_bytes(task.stdout)
    else:
        print(task.stdout.decode().strip())
    return task.stdout
def audit():
    raw=json.loads(run('sculta','lint','--json','lowe.sculta',out='lint.json'))
    owners=json.loads(Path('cad.json').read_text())['owners']
    legs,groups,_=pack.cad()
    bones=pack.joints(legs)
    links={n:set() for n in owners}
    tally=Counter()
    for flag in raw['findings']:
        if flag['code']!='PART_INTERSECTION':
            raise ValueError(flag)
    for pair in raw['contacts']:
        if pair['kind'] not in ('Intersecting','FlushContact'):continue
        a,b=pair['a'],pair['b']
        key,other=owners[a],owners[b]
        u,v=pack.binding(key),pack.binding(other)
        if key==other:
            category='same_module'
            links[a].add(b)
            links[b].add(a)
        elif u==v:category='same_bone'
        elif bones[u][0]==v or bones[v][0]==u:category='adjacent_joint'
        else:raise ValueError(('unexpected contact',pair))
        if pair['kind']=='Intersecting':tally[category]+=1
    for name in groups:
        reached={name}
        pending=[name]
        while pending:
            for n in links[pending.pop()]-reached:
                pending.append(n)
                reached.add(n)
        assert reached=={n for n in owners if owners[n]==name},('loose hardware',name)
    print(len(owners),'closed solids, contact warnings by class',dict(tally))
    print('Envelope in metres',pack.center(dict(enumerate(g for p in groups.values() for g in p.values())))[1])
    print('Hull and turret',pack.center(dict(enumerate(g for n,p in groups.items() if not n.startswith(('Cannon','Leg')) for g in p.values())))[1])
if __name__=='__main__':
    src=Path(__file__).resolve().parent
    if len(sys.argv)!=2:sys.exit('Usage: python rebuild.py OUTPUT_DIRECTORY')
    dest=Path(sys.argv[1]).resolve()
    if dest==src or any(dest.glob('*')):sys.exit('Choose a new or empty output directory.')
    dest.mkdir(parents=True,exist_ok=True)
    import os
    os.chdir(dest)
    Path('previews').mkdir(exist_ok=True)
    run(sys.executable,str(src/'design.py'))
    start=time.monotonic()
    report=run('sculta','eval','--strict','--critique','--scene','--out','lowe.glb','--view','quad','--size','1200','--render','previews/lowe_check_quad.png','lowe.sculta',out='cad.log')
    print(report.splitlines()[0].decode())
    audit()
    pack.mechanism()
    t=time.monotonic()
    import bake
    bake.run_drives()
    print('BoneDry seconds',round(time.monotonic()-t,2))
    import export
    export.export()
    print('Build seconds',round(time.monotonic()-start,2))
