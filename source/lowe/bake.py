"""Bake drive channels in BoneDry. Project the six contact chains onto exact soles
and convert the world-space rigid channels to glTF local skeletal tracks."""
from pack import *
from math import *
import subprocess,time
clips={'idle':(3.6,.035,6,1.3,0),'walk':(1.8,.082,1.65,-1.05,0),
       'fire_cannon':(1.2,-.103,0,3.8,-.34),'turret_turn_check':(4,.016,80,5,0),'death_slump':(1.4,-.54,-8,-12,-.043)}
def run_drives():
 for name,(t,height,yaw,pitch,recoil) in clips.items():
  # Export non-looping strokes. Seam closure and phase offsets belong to
  # the per-foot contact pass. A servo cycle can be sampled at either end.
  lines=[Path('rig.bd').read_text(), f'clip = rig | animate(name="{name}",duration={t},fps=30,loop=false)']
  def drive(key,a):
   lines.append(f' | actuate("drive_{key}",from=0,to={a:.6f},ease="linear",cyclic=false)')
  drive('Hull_Core',height)
  if yaw:drive('Turret_Yaw',yaw)
  drive('Cannon_Pitch',pitch)
  if recoil:drive('Cannon_Recoil',recoil)
  if name in ['walk','death_slump']:
   for tag in legs:
    drive(f'Leg_{tag}_Femur',12 if name=='walk' else 2)
    drive(f'Leg_{tag}_Tibia',-9 if name=='walk' else -5)
  Path(name+'.bd').write_text('\n'.join(lines)+'\n')
  path='bakes/'+name+'.glb'
  result=subprocess.run(['bonedry','eval','--strict','--out',path,name+'.bd'],capture_output=True,text=True)
  if result.returncode:raise ValueError(result.stderr[:900])
  print(name,json.loads(result.stdout)['clip_frames'])
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def quat(axis,angle):return (*[sin(angle/2)*x for x in axis],cos(angle/2))
def conj(q):return (-q[0],-q[1],-q[2],q[3])
def mul(q,v):
 x,y,z,w=q;a,b,c,d=v
 return (w*a+x*d+y*c-z*b,w*b+y*d+z*a-x*c,w*c+z*d+x*b-y*a,w*d-x*a-y*b-z*c)
def apply(q,v):return mul(mul(q,(*v,0)),conj(q))[:3]
def read_bake(name):
 j,d=read('bakes/'+name+'.glb');anim=j['animations'][0];poses={}
 by_name={n['name']:n for n in j['nodes']}
 assert set(bones)==set(by_name)-{'Rig_Lowe'}
 for n,(parent,*_) in bones.items():
  if parent:assert by_name[n]['extras']['bonedry_parent']==parent
 for ch in anim['channels']:
  track=anim['samplers'][ch['sampler']]
  key=j['nodes'][ch['target']['node']]['name']
  poses[key,ch['target']['path']]=get(j,d,track['output'])
 curves={}
 for n,(par,p,a,kind) in bones.items():
  if kind=='fixed':continue
  axis=y_up(a)
  if kind=='hinge':
   delta=[mul(conj(u),v) for u,v in zip(poses[par,'rotation'],poses[n,'rotation'])]
   curves[n]=[2*atan2(dot(q[:3],axis),q[3]) for q in delta]
  else:
   v=poses[n,'translation'];u=poses[par,'translation']
   rel=[apply(conj(q),sub(w,t)) for q,w,t in zip(poses[par,'rotation'],v,u)]
   curves[n]=[dot(sub(t,rel[0]),axis) for t in rel]
 return curves
legs,groups,mats=cad();bones=joints(legs)
Path('bakes').mkdir(exist_ok=True)
if __name__=='__main__':
 run_drives()
 for k in clips:
  c=read_bake(k);print(k,[(n,round(c[n][0],5),round(c[n][len(c[n])//2],4),round(c[n][-1],4)) for n in ['Hull_Core','Turret_Yaw','Cannon_Pitch','Cannon_Recoil','Leg_FL_Femur']])
