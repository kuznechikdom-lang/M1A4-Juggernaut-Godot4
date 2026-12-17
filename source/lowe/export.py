"""Join BoneDry strokes as standard skinned glTF 2.0 animation channels."""
from bake import *
import sys
def rigid():
 j,d=blank()
 j['materials']=mats
 for m in mats:
  if m['name']=='Legion_optic':
   m['emissiveFactor']=[1,.009,.009]
   m['extensions']={'KHR_materials_emissive_strength':{'emissiveStrength':4.2}}
 j['extensionsUsed']=['KHR_materials_emissive_strength']
 rows=[];names=list(bones)
 for n,(parent,p,a,kind) in bones.items():
  x,y,z=y_up(p)
  rows.append((1,0,0,0,0,1,0,0,0,0,1,0,-x,-y,-z,1))
  obj=dict(name=n,translation=y_up(sub(p,bones[parent][1]) if parent else p))
  if parent:j['nodes'][names.index(parent)].setdefault('children',[]).append(names.index(n))
  j['nodes'].append(obj)
 j['skins']=[dict(name='Rig_Lowe',skeleton=0,joints=list(range(len(names))),inverseBindMatrices=put(j,d,rows,'MAT4'))]
 j['scenes'][0]['nodes'].append(0)
 parts=[];triangles=0
 kg={'Hull_Core':3950,'Hull_Front_Glacis':1140,'Hull_Rear_Block':970,'Hull_Front_Visor_Red':22,'Turret_Main_Body':3860,'Turret_Mantlet':580,'Turret_Top_Hatch':368,'Turret_Rear_Radiator_Grille':460,'Turret_Base_Ring':625,'Cannon_Barrel':644,'Cannon_Breech_Collar':208,'Cannon_Fume_Extractor':118}
 for name,group in groups.items():
  bone=binding(name)
  idx=names.index(bone)
  point,size=center(group)
  mass=kg.get(name,356)
  if name.startswith('Leg_'):mass={'Coxa':226,'Femur':388,'Tibia':476,'Knee_Joint':148,'Armor_Cap':71}[name[7:]]
  tris=sum(len(row[2])//3 for row in group.values());triangles+=tris
  node=dict(name=name,skin=0,mesh=mesh(j,d,name,group,joint=idx))
  j['scenes'][0]['nodes'].append(len(j['nodes']))
  j['nodes'].append(node)
  parts.append(dict(name=name,bone=bone,mass_kg=mass,local_center=[round(x,6) for x in point],size=[round(x,6) for x in size],triangles=tris))
 report=dict(rig='Rig_Lowe',coordinates='Model-local metres at bind pose, +Y up, -Z forward. Mass values estimated for gameplay.',triangles=triangles,total_mass_kg=sum(a['mass_kg'] for a in parts),parts=parts)
 Path('lowe_parts_manifest.json').write_text(json.dumps(report,indent=2)+'\n')
 print('GLB',len(parts),'modules',len(rows),'bones',triangles,'tris',report['total_mass_kg'],'kg')
 return j,d

def smooth(t):
 t=min(1.,max(0.,t));return t*t*(3-2*t)
def sample(curve,t):
 t=max(0,min(1,t))*(len(curve)-1);i=int(t)
 return curve[i]+(curve[min(i+1,len(curve)-1)]-curve[i])*(t-i)
def frame(name,t,c):
 T,R={},{}
 def drive(n,level):return sample(c[n],abs(level))*copysign(1,level)
 h=yaw=pitch=slide=lean=roll=forward=splay=sway=kick=0
 if name=='idle':
  h=.8*sin(tau*t);yaw=.92*sin(tau*t);pitch=.44*sin(2*tau*t)
 elif name=='walk':
  forward=1.12*t
  h=-.7*cos(2*tau*t);sway=.05*sin(tau*t)
  roll=.013*sin(tau*t);yaw=sin(tau*t);pitch=.7*sin(2*tau*t)
 elif name=='fire_cannon':
  u=t*clips[name][0]-.18
  slide=smooth(u/.057)*(1-smooth((u-.099)/.38))
  h=smooth(u/.134)*(1-smooth((u-.13)/.46))
  kick=-.146*h
  lean=.032*h-.011*smooth((u-.24)/.11)*(1-smooth((u-.35)/.48))
  pitch=.58*slide+.31*h
 elif name=='turret_turn_check':
  yaw=sin(tau*t);h=sin(tau*2*t);pitch=sin(2*tau*t)
 else:
  h=smooth((t-.05)/.43)-.14*smooth((t-.48)/.12)*(1-smooth((t-.60)/.32))
  splay=h;pitch=smooth((t-.22)/.64);yaw=smooth(t/.7);slide=h
  lean=-.016*h;roll=-.025*h
 T['Root']=(0,forward,0)
 T['Hull_Core']=add(bones['Hull_Core'][1],(sway,kick,drive('Hull_Core',h)))
 R['Hull_Core']=mul(quat((1,0,0),lean),quat((0,1,0),roll))
 R['Turret_Yaw']=quat((0,0,1),drive('Turret_Yaw',yaw))
 R['Cannon_Pitch']=quat((1,0,0),drive('Cannon_Pitch',pitch))
 T['Cannon_Recoil']=add(sub(bones['Cannon_Recoil'][1],bones['Cannon_Pitch'][1]),(0,drive('Cannon_Recoil',slide),0))
 for tag,(hip,base,knee,toe) in legs.items():
  prefix='Leg_'+tag+'_'
  x,y,_=sub(toe,hip);a=atan2(y,x)
  target=list(toe)
  if name=='walk':
   phase=(t+(0 if tag in ('FL','MR','RL') else .5))%1
   swing=smooth(2*phase-1)
   target[1]+=1.12*(.25-phase+swing)
   if phase>.5:
    lift=sin(tau*(phase-.5))**2
    channel=c[prefix+'Femur']
    target[2]=.34*sample(channel,lift)/channel[-1]
  if splay:
   reach=(.46 if tag[0]=='M' else .51)*splay
   target[0]+=cos(a)*reach;target[1]+=sin(a)*reach
  # In the translating chassis frame the coxa defines one vertical plane.
  # Resolve both rigid struts in that plane with the knee on the high side.
  pt=add(apply(conj(R['Hull_Core']),sub(target,T['Hull_Core'])),bones['Hull_Core'][1])
  dx,dy,dz=sub(pt,hip)
  local=atan2(dy,dx)-a
  u=dist(base,knee);v=dist(knee,toe)
  radius=hypot(dx,dy)-dist(base,hip)
  reach=hypot(radius,dz)
  assert abs(u-v)<reach<u+v,(tag,name,t,reach,u+v)
  alpha=atan2(dz,radius)+acos((u*u+reach*reach-v*v)/(2*u*reach))
  beta=atan2(dz-u*sin(alpha),radius-u*cos(alpha))
  rest=asin((knee[2]-base[2])/u);rest2=asin((toe[2]-knee[2])/v)
  R[prefix+'Coxa']=quat((0,0,1),atan2(sin(local),cos(local)))
  axis=bones[prefix+'Femur'][2]
  R[prefix+'Femur']=quat(axis,alpha-rest)
  R[prefix+'Tibia']=quat(axis,beta-alpha-(rest2-rest))
 return T,R
def export():
 j,d=rigid();j['animations']=[]
 for name,(duration,*_) in clips.items():
  c=read_bake(name)
  N=round(60*duration)
  keys=[frame(name,i/N,c) for i in range(N+1)]
  motion={'name':name,'channels':[],'samplers':[]}
  time_id=put(j,d,[(duration*i/N,) for i in range(N+1)],'SCALAR',bounds=True)
  for k,mode in enumerate(('translation','rotation')):
   for n in keys[0][k]:
    values=[]
    for f in keys:
     val=f[k][n]
     if k:
      q=(*y_up(val),val[3])
      values.append(tuple(-x for x in q) if values and dot(values[-1],q)<0 else q)
     else:values.append(y_up(val))
    if name in ['idle','walk','turret_turn_check'] and n!='Root':
     assert dist(values[0],values[-1])<.00001
     values[-1]=values[0]
    chan=put(j,d,values,'VEC4' if k else 'VEC3')
    motion['channels'].append({'sampler':len(motion['samplers']),'target':{'node':list(bones).index(n),'path':mode}})
    motion['samplers'].append({'input':time_id,'interpolation':'LINEAR','output':chan})
  j['animations'].append(motion)
 save('lowe_rigged_animated.glb',j,d)
 print([m['name'] for m in j['animations']])
if __name__=='__main__':export()
