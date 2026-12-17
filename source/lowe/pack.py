"""Small uncompressed GLB reader/writer. Preserve Sculta vertex positions and split normals."""
from pathlib import Path
import math,json,struct
from collections import defaultdict
def read(path):
 with open(path,'rb') as f:
  assert f.read(4)==b'glTF'
  f.seek(12)
  n,t=struct.unpack('<I4s',f.read(8))
  j=json.loads(f.read(n))
  n,t=struct.unpack('<I4s',f.read(8))
  return j,f.read(n)
def blank():
 return {'asset':{'version':'2.0','generator':'Sculta 0.4.7 / BoneDry 0.2.0 / Lowe rigid pack'},'scenes':[{'nodes':[]}],'scene':0,'nodes':[],'meshes':[],'accessors':[],'bufferViews':[]},bytearray()
fmt={5126:'f',5125:'I',5123:'H',5121:'B'}
def get(j,data,k):
 a=j['accessors'][k];v=j['bufferViews'][a['bufferView']]
 n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
 s=struct.Struct('<'+str(n)+fmt[a['componentType']])
 start=v.get('byteOffset',0)+a.get('byteOffset',0)
 assert v.get('byteStride',s.size)==s.size
 return list(s.iter_unpack(data[start:start+s.size*a['count']]))
def put(j,d,arr,kind='VEC3',ctype=5126,bounds=False):
 d+=bytes(-len(d)%4)
 st=struct.Struct('<'+str(len(arr[0]))+fmt[ctype])
 v={'buffer':0,'byteOffset':len(d),'byteLength':len(arr)*st.size}
 a={'bufferView':len(j['bufferViews']),'componentType':ctype,'type':kind,'count':len(arr)}
 if bounds:a.update(min=list(map(min,zip(*arr))),max=list(map(max,zip(*arr))))
 j['bufferViews'].append(v)
 j['accessors'].append(a)
 d+=b''.join(st.pack(*r) for r in arr)
 return len(j['accessors'])-1
def save(path,j,d):
 d+=bytes(-len(d)%4);j['buffers']=[{'byteLength':len(d)}]
 s=json.dumps(j,separators=(',',':'),allow_nan=False).encode()
 s+=b' '*(-len(s)%4)
 Path(path).write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(d)+len(s),len(s),b'JSON')+s+struct.pack('<I4s',len(d),b'BIN\0')+d)
def sub(p,q):return tuple(a-b for a,b in zip(p,q))
def add(p,q):return tuple(a+b for a,b in zip(p,q))
def y_up(p):return (p[0],p[2],-p[1])
def cad():
 info=json.loads(Path('cad.json').read_text())
 src,data=read('lowe.glb')
 groups=defaultdict(lambda:defaultdict(lambda:[[],[],[]]))
 for node in src['nodes']:
  assert node['extras']['sculta']['watertight'] and node['extras']['sculta']['components']==1
  name=info['owners'][node['name']]
  for prim in src['meshes'][node['mesh']]['primitives']:
   pos,norm,idx=groups[name][prim['material']]
   idx.extend((len(pos)+i,) for i, in get(src,data,prim['indices']))
   pos.extend(add(p,node['translation']) for p in get(src,data,prim['attributes']['POSITION']))
   norm.extend(get(src,data,prim['attributes']['NORMAL']))
 assert len(groups)==46
 return info['hinges'],groups,src['materials']
def mesh(j,d,name,groups,offset=(0,0,0),joint=None):
 mesh={'name':name,'primitives':[]}
 for m,(pos,norm,idx) in groups.items():
  att={'POSITION':put(j,d,[sub(p,offset) for p in pos],bounds=True),'NORMAL':put(j,d,norm)}
  if joint!=None:
   att['JOINTS_0']=put(j,d,[(joint,0,0,0)]*len(pos),'VEC4',5121)
   att['WEIGHTS_0']=put(j,d,[(1.,0.,0.,0.)]*len(pos),'VEC4')
  mesh['primitives'].append({'attributes':att,'material':m,'indices':put(j,d,idx,'SCALAR',5123)})
 j['meshes'].append(mesh)
 return len(j['meshes'])-1
def center(g):
 xyz=list(zip(*(pt for pos,_,_ in g.values() for pt in pos)))
 return tuple((min(a)+max(a))/2 for a in xyz), tuple(max(a)-min(a) for a in xyz)
def binding(n):
 if n.startswith('Hull_'):return 'Hull_Core'
 if n.startswith('Turret_'):return 'Cannon_Pitch' if n=='Turret_Mantlet' else 'Turret_Yaw'
 if n.startswith('Cannon_'):return 'Cannon_Pitch' if n=='Cannon_Breech_Collar' else 'Cannon_Recoil'
 return n.replace('Knee_Joint','Tibia').replace('Armor_Cap','Tibia')
def joints(legs):
 # Each entry gives the parent, CAD pivot, joint axis and actuator type.
 Bones={'Root':(None,(0,0,0),(0,0,1),'fixed'),
  'Hull_Core':('Root',(0,0,1.31),(0,0,1),'slider'),
  'Turret_Yaw':('Hull_Core',(0,0,1.747),(0,0,1),'hinge'),
  'Cannon_Pitch':('Turret_Yaw',(0,1.696,2.414),(1,0,0),'hinge'),
  'Cannon_Recoil':('Cannon_Pitch',(0,2.46,2.414),(0,1,0),'slider')}
 for leg,pts in legs.items():
  x,y,_=sub(pts[-1],pts[0]);l=math.hypot(x,y)
  parent='Hull_Core'
  for i,suffix in enumerate(['Coxa','Femur','Tibia','Foot_Tip']):
   n=f'Leg_{leg}_{suffix}'
   Bones[n]=(parent,tuple(pts[i]),(0,0,1) if i==0 else (y/l,-x/l,0),'fixed' if i==3 else 'hinge')
   parent=n
 return Bones
def vec(p):return '('+','.join(f'{v:.8f}' for v in p)+')'
def mechanism():
 legs,groups,mats=cad();bones=joints(legs)
 j,d=blank();j['materials']=mats
 driver={'Turret_Yaw':'Turret_Main_Body','Cannon_Pitch':'Turret_Mantlet','Cannon_Recoil':'Cannon_Barrel'}
 lines=['rig = load("mechanism.glb")']
 for n,(parent,p,a,kind) in bones.items():
  key=driver.get(n,n)
  if key not in groups:
   lines.append(f' | part_box("{n}",size=(0.05,0.05,0.05),at={vec(p)})')
   continue
  g=groups[key];pivot,_=center(g)
  j['scenes'][0]['nodes'].append(len(j['nodes']))
  j['nodes'].append({'name':n,'translation':pivot,'mesh':mesh(j,d,n,g,pivot)})
 save('mechanism.glb',j,d)
 lines.append(' | rig_from_parts(root="Root",name="Rig_Lowe",density=780)')
 for n,(parent,p,a,kind) in bones.items():
  if parent:lines.append(f' | joint("drive_{n}",parent="{parent}",child="{n}",type="{kind}",anchor={vec(p)},axis={vec(a)})')
 Path('rig.bd').write_text('\n'.join(lines)+'\n')
 print('Mechanism',len(j['nodes']),'physical drivers,',len(bones),'joints')
if __name__=='__main__':mechanism()
