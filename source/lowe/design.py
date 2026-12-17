"""Löwe design in metres. Only emits Sculta-Pipe commands, no mesh authoring API."""
from math import *
from pathlib import Path
import json
out=['# Legion / Lowe  |  axes X-starboard Y-forward Z-up','units("m")']
owners={}
hinges={}
scheme={'A':('Carbon_armor','2C3138',.45,.62),'B':('Slate_bevel','424953',.49,.51),'F':('Forged_steel','1B1F24',.82,.38),'C':('Socket','0e1218',.52,.51),'D':('Duct_lip','343B46',.67,.43),'S':('Turned_nickel','69737D',.86,.34),'R':('Legion_optic','FF1A1A',.15,.22),'G':('Ruby_glass','8e1120',.32,.19)}
def f(n):
 if type(n) in (tuple,list):
  a,b='()' if type(n)==tuple else '[]'
  return a+','.join(map(f,n))+b
 return str(round(float(n),6))
def mat(key):
 name,c,m,r=scheme[key]
 rgb=tuple(x/255 for x in bytes.fromhex(c))
 return f' | mat("{name}",color={f(rgb)},metallic={m},roughness={r}'+(',emissive=(1,0.008,0.008)' if key=='R' else '')+')'
def group(name):
 global slot,count
 slot=name;count=0
 out.append('\n# '+slot)
def emit(expr,m='A',post=''):
 global count
 if slot.startswith('Hull_Side_Armor') and count==0:
  post+=' | cut(cyl(1.1,0.66,segs=48,at=(0,0,1.93)))'
  for y in [-1.23,1.27]:
   post+=' | cut(cyl(.371,.61,at='+f(((1.183 if slot.endswith('R') else -1.183),y*1.164,1.12))+'))'
 if slot=='Turret_Mantlet' and count==0:
  post+=' | cut(cyl(.233,1.32,axis=y,at=(0,2.1,2.414)))'
 if slot.endswith('_Femur') and count in [0,1]:
  expr+=' | cut(cyl(.226,.77,axis=y,at='+f((k,0,h))+')) | cut(cyl(.179,.7,axis=y,at=(.342,0,0)))'
 if slot.endswith('_Tibia') and (count==0 or (count==2 and slot[4]!='M')):
  expr+=' | cut(cyl(.197,.88,axis=y,at='+f((k,0,h))+'))'
 name=slot if count==0 else slot+'__'+str(count).zfill(3)
 count+=1
 out.append(f'{name} = '+expr+post+mat(m))
 owners[name]=slot
def pos(p):return ' | move'+f(p)
def rot(rx=0,ry=0,rz=0):return ' | rot'+f((rx,ry,rz))
def box(sz,p,m='A',w=0,turn=(0,0,0),post=''):
 emit('box'+f(sz)+(f' | bevel(all,{w})' if w else '')+(rot(*turn) if any(turn) else '')+pos(p),m,post)
def cyl(r,h,p,m='F',axis='z',n=24,post=''):
 emit(f'cyl({r},{h},axis={axis},segs={n})'+pos(p),m,post)
def lathe(profile,p,m='F',axis='z',n=32,post=''):
 emit(f'revolve({f(profile)},segs={n}) | smooth(angle=32)'+{'x':rot(0,90),'y':rot(-90),'z':''}[axis]+pos(p),m,post)
def loft(levels,m='A',post=''):
 emit('loft('+f(levels)+')',m,post)
def poly(poly,z0,z1,m='A',post=''):
 emit(f'extrude2d({f(poly)},{f(z0)},{f(z1)})',m,post)
def rect(x,y,w,d,c):
 a,b=w/2,d/2
 return [(x+u,y+v) for u,v in [(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c),(-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c)]]
def armor(levels,m='A',post=''):
 loft([(z,rect(*params)) for z,*params in levels],m,post)
def twin(points):return points+[(-x,y) for x,y in reversed(points)]
def hull(profiles,m='A'):
 loft([(z,twin(row)) for z,row in profiles],m)
def bolt(p,r=.035,axis='z',post=''):
 cyl(r,.025,p,'S',axis,6,post)
def yz(points,x0,x1,m='A',post=''):
 # local (y,z,x) to (x,y,z)
 poly(points,x0,x1,m,rot(90,0,90)+post)
def xz(points,y0,y1,m='A',post=''):
 poly(points,-y1,-y0,m,rot(90)+post)
def opt(p,r,post=''):
 x,y,z=p
 lathe([(.94*r,0),(r,.03),(r,.09),(.85*r,.116),(.70*r,.116),(.69*r,.07),(.58*r,.07),(.58*r,0),(.94*r,0)],p,'F','y',32,post)
 cyl(r*.61,.09,(x,y+.045,z),'G','y',32,post)
 cyl(r*.32,.014,(x,y+.091,z),'R','y',24,post)
# Underframe. Tapered hull, skid strips and access panels on the belly.
group('Hull_Core')
hull([(.79,[(.47,1.52),(.75,1.22),(.78,-.91),(.57,-1.46)]),
 (.95,[(.59,1.91),(.97,1.37),(.98,-1.23),(.78,-1.76)]),
 (1.34,[(.77,1.92),(1.08,1.32),(1.08,-1.28),(.78,-1.83)]),
 (1.61,[(.64,1.68),(.96,1.21),(.96,-1.21),(.70,-1.63)])],'F')
armor([(.706,0,.03,1.01,2.52,.24),(.77,0,.03,1.34,2.82,.23),(.79,0,.03,1.36,2.82,.23)])
for i in [-1,0,1]:
 box((.84,.72,.034),(0,.03+i*.76,.69),'D',.015)
 for s in [-1,1]:
  bolt((s*.35,.27+i*.76,.665))
for s in [-1,1]:
 box((.082,1.87,.052),(s*.528,.05,.736),'F',.016)
# Armoured longitudinal runner plates and segmented service latches
for s in [-1,1]:
 for j in [-1,1]:
  box((.09,.57,.047),(s*.521,j*.74,.701),'D',.014)
  for off in [-.2,.2]:bolt((s*.521,j*.74+off,.671),.028)
 for y in [-.33,.33]:
  box((.12,.24,.051),(.283*s,y,.663),'F',.012)
# Front is a stack of three armoured surfaces around a dark horizontal slot.
group('Hull_Front_Glacis')
armor([(.89,0,2.04,.92,.72,.16),(1.10,0,2.29,1.75,1.48,.24),(1.30,0,2.29,1.98,1.52,.24),(1.48,0,2.14,1.78,1.28,.19)])
armor([(1.47,0,2.23,1.58,1.08,.12),(1.68,0,2.15,1.65,1.07,.15)],'C')
armor([(1.636,0,2.24,1.78,1.17,.16),(1.73,0,2.15,1.94,1.23,.20),(1.91,0,1.98,1.58,.99,.21)],'B')
xz([(-.52,1.09),(.52,1.09),(.65,1.285),(-.65,1.285)],3.012,3.066,'D')
for s in [-1,1]:
 for z in [1.15,1.238]:bolt((s*.46,3.074,z),.024,'y')
 box((.24,.058,.068),(.56*s,2.64,1.799),'F',.012,(-30,0,0))
armor([(.836,0,2.088,.798,.632,.118),(.891,0,2.064,.93,.694,.127)],'D')
for j in range(-2,3):
 box((.051,.439,.052),(.128*j,2.117,.826),'F',.014)
group('Hull_Front_Visor_Red')
xz([(-.53,1.604),(-.217,1.516),(.217,1.516),(.53,1.604)],2.732,2.795,'R')
xz([(-.24,1.528),(.24,1.528),(.415,1.574),(-.415,1.574)],2.794,2.804,'R')
group('Hull_Rear_Block')
armor([(.87,0,-1.83,1.18,.81,.19),(1.008,0,-1.91,1.76,.98,.18),(1.52,0,-1.89,1.86,.98,.19),(1.71,0,-1.79,1.62,.88,.15)])
box((1.17,.085,.45),(0,-2.39,1.258),'F',.038)
box((1.04,.034,.33),(0,-2.442,1.258),'C',.015)
for j in range(-7,8):
 box((.032,.042,.30-.013*max(0,abs(j)-5)),(.068*j,-2.471,1.258),'D',.007)
armor([(.805,0,-1.856,1.003,.678,.102),(.883,0,-1.85,1.163,.73,.11)],'D')
for j in range(-2,3):box((.665,.036,.042),(0,-1.84+j*.098,.797),'F',.009)
for s,name in [(-1,'L'),(1,'R')]:
 group('Hull_Side_Armor_'+name)
 armor([(1.10,.955*s,-.02,.29,3.31,.10),(1.47,1.035*s,-.02,.46,3.58,.15),(1.61,1.038*s,-.02,.343,3.35,.14),(1.77,1.045*s,-.02,.23,2.91,.105)])
 for i in [-1,1]:
  box((.092,.69,.15),(s*1.223,i*.82,1.416),'D',.035)
  for j in [-1,1]:bolt((1.279*s,i*.82+j*.25,1.416),.028,'x')
 for j in range(-4,5):
  box((.09,.043,.19),(s*1.118,j*.17,1.632),'F',.009,(-24,17*s,0))
 for off in [-1,1]:
  for j in range(4):
   box((.025,.04,.173),(1.255*s,off*(.488+j*.11),1.464),'F',.005,(off*22,0,0))
# Rotating collar and undercut turret bustle
group('Turret_Base_Ring')
lathe([(.831,1.57),(.868,1.61),(.868,1.69),(.819,1.72),(.819,1.81),(1.09,1.845),(1.09,1.935),(.99,1.978)],(0,0,0),'F','z',56)
for i in range(32):
 a=2*pi*i/32
 box((.08,.116,.085),(.831*cos(a),.831*sin(a),1.77),'D',.012,(0,0,degrees(a)))
group('Turret_Main_Body')
hull([(1.93,[(.44,1.51),(.96,.80),(1.21,-.37),(1.16,-1.57),(.78,-2.62)]),
 (2.12,[(.63,1.79),(1.20,.85),(1.49,-.50),(1.41,-1.88),(1.16,-2.615)]),
 (2.29,[(.69,1.85),(1.32,.94),(1.55,-.56),(1.53,-1.94),(1.18,-2.76)]),
 (2.68,[(.51,1.57),(1.04,.76),(1.265,-.58),(1.22,-1.82),(.97,-2.675)])])
# Split glacis wedges either side of the mantlet. Narrow bevel catches the key light.
for s in [-1,1]:
 post='' if s>0 else ' | scale(-1,1,1)'
 def panel(rows,m):loft([(z,row) for z,row in rows],m,post)
 panel([(2.171,[(.38,1.85),(.69,1.87),(1.408,.89),(1.32,.53),(.47,.86)]),
        (2.314,[(.38,1.94),(.71,1.93),(1.425,.925),(1.35,.53),(.47,.86)]),
        (2.652,[(.40,1.735),(.552,1.697),(1.159,.855),(1.11,.57),(.47,.86)])],'B')
 box((.071,1.0,.085),(s*.813,1.269,2.644),'D',.012,(0,0,36*s))
 for i in range(3):bolt((s*(.566+.246*i),1.637-i*.331,2.686),.031)
 for i in range(2):
  box((.14,.42,.065),(s*.64,.22-i*.76,2.706),'F',.018)
# Swept side vanes
for s,name in [(-1,'L'),(1,'R')]:
 group('Turret_Cheek_Shield_'+name)
 post='' if s>0 else ' | scale(-1,1,1)'
 panel([(2.10,[(1.28,.53),(1.45,.31),(1.585,-.65),(1.528,-2.055),(1.36,-2.33),(1.18,-.78)]),
 (2.27,[(1.249,.87),(1.466,.6),(1.665,-.68),(1.667,-2.32),(1.42,-2.59),(1.20,-.77)]),
 (2.719,[(1.235,-.19),(1.527,-.57),(1.744,-1.31),(1.719,-2.65),(1.535,-2.831),(1.295,-1.41)]),
 (2.948,[(1.488,-1.126),(1.589,-1.271),(1.719,-2.02),(1.678,-2.55),(1.572,-2.745),(1.50,-2.27)])],'B')
 yz([(-2.51,2.52),(-1.39,2.595),(-.85,2.48),(-1.7,2.35),(-2.31,2.34)],1.61,1.697,'A',post)
 for y in [-1.62,-2.26]:bolt((1.7,y,2.466),.037,'x',post)
 # Exposed lower wing hinges and paired panel screw rows
 for y in [-.94,-1.265]:
  cyl(.071,.058,(1.67,y,2.371),'F','x',16,post)
  bolt((1.71,y,2.371),.038,'x',post)
 for i in range(5):
  box((.041,.051,.172),(1.682,-1.67-i*.135,2.421),'F',.007,(32,0,0),post)
 for y in [-1.25,-2.36]:
  bolt((1.712,y,2.606),.022,'x',post)
group('Turret_Top_Hatch')
hull([(2.672,[(.36,1.46),(.928,.52),(1.117,-.73),(.714,-1.61)]),
      (2.741,[(.364,1.442),(.901,.51),(1.098,-.73),(.70,-1.59)]),
      (2.785,[(.33,1.36),(.833,.5),(.995,-.72),(.637,-1.525)])],'D')
armor([(2.783,0,-.496,1.31,1.556,.208),(2.825,0,-.496,1.203,1.44,.184)],'A')
for s in [-1,1]:
 box((.122,.45,.07),(.522*s,-.518,2.842),'B',.022)
 for y in [-1.07,.062]:bolt((s*.419,y,2.831))
 for k in range(4):
  box((.255,.049,.043),(s*.78,-.9+k*.148,2.798),'F',.011,(0,0,11*s))
box((.44,.47,.09),(0,.765,2.812),'F',.027)
box((.276,.33,.06),(0,.77,2.882),'B',.018)
# Segmented deck armour and the interrupted centre rail
for s in [-1,1]:
 post='' if s>0 else ' | scale(-1,1,1)'
 poly([(.22,1.46),(.519,1.546),(.951,.73),(.77,.537),(.55,.771)],2.697,2.748,'D',post)
 for i in range(3):
  box((.118,.357,.072),(s*(.453+i*.141),1.216-i*.29,2.764),'B',.017,(0,0,26*s))
  bolt((s*(.46+i*.141),1.201-i*.29,2.807),.026)
 for y in [-1.345,.375]:
  box((.422,.129,.054),(s*.331,y,2.798),'F',.017)
  for off in [-.132,.132]:
   bolt((s*.331+off,y,2.83),.022)
 for j in range(5):
  box((.038,.175,.038),(s*(1.054-j*.063),-.653+j*.252,2.741),'B',.007,(0,0,6*s))
group('Turret_Rear_Radiator_Grille')
hull([(2.073,[(1.20,-1.62),(1.32,-2.16),(1.035,-2.56)]),
      (2.308,[(1.37,-1.65),(1.561,-2.432),(1.26,-3.397)]),
      (2.66,[(1.11,-1.69),(1.396,-2.305),(1.22,-3.299)])],'C')
for s in [-1,1]:
 post='' if s>0 else ' | scale(-1,1,1)'
 for k in range(10):
  y=-1.9-k*.149
  width=1.233-.131*max(0,k-6)/3
  box((width,.092,.098),((width/2+.088)*s,y,2.687-.01*abs(k-4)),'D',.014,(-24,0,-3*s))
  box((1.104,.088,.024),(s*.635,-3.407+k*.011,2.309+k*.038),'D',.006,(21,0,0))
 for k in range(9):
  y=-2.24-.13*k
  x=1.528-max(0,k-1)*.042
  box((.15,.053,.415),(s*x,y,2.442),'D',.012,(27,-16*s,-12*s))
 for k in range(4):
  box((.083,.405,.065),(s*1.186,-1.94-.31*k,2.697),'A',.015)
yz([(-3.474,2.323),(-3.368,2.758),(-1.589,2.796),(-1.551,2.664),(-2.588,2.10)],-.075,.075,'B')
# Brace the outer edges of the radiator with inset return grilles.
for s in [-1,1]:
 for j in range(6):
  box((.102,.045,.30),(s*(1.195+.018*j),-3.32+.076*j,2.488),'B',.007,(24,0,-12*s))
# Main optic bridge and cradle
group('Turret_Mantlet')
armor([(1.95,0,1.496,.68,1.02,.16),(2.195,0,1.604,.928,1.176,.12),(2.602,0,1.606,.925,1.15,.13),(2.762,0,1.423,.74,1.034,.14)],'D')
box((.786,.755,.119),(0,1.626,2.761),'A',.05)
box((.416,.561,.08),(0,1.62,2.839),'F',.029)
box((.278,.405,.045),(0,1.62,2.887),'B',.018)
for s in [-1,1]:
 cyl(.239,.162,(s*.443,1.696,2.373),'F','x',24)
 cyl(.154,.044,(s*.534,1.696,2.373),'B','x',20)
 bolt((s*.567,1.696,2.373),.058,'x')
 for j in range(3):bolt((s*.306,1.32+j*.276,2.827),.027)
opt((0,2.189,2.12),.115)
group('Cannon_Breech_Collar')
lathe([(.294,1.838),(.341,1.954),(.341,2.181),(.291,2.26),(.258,2.26),(.255,2.405),(.225,2.475),(.182,2.475),(.182,1.838),(.294,1.838)],(0,0,2.414),'F','y')
for i in range(12):
 a=i*pi/6
 box((.058,.151,.039),(.254*sin(a),2.322,2.414+.254*cos(a)),'D',.008,(0,degrees(a),0))
group('Cannon_Barrel')
lathe([(.13,2.238),(.143,2.459),(.143,2.65),(.119,7.708),(.098,7.997),(.071,7.997),(.071,2.238),(.13,2.238)],(0,0,2.414),'D','y',40)
for y,r in [(2.48,.169),(2.573,.164),(2.734,.152),(6.986,.136)]:
 lathe([(r,y),(r,y+.048),(r-.018,y+.059),(r-.031,y+.059),(r-.031,y),(r,y)],(0,0,2.414),'F','y',36)
group('Cannon_Fume_Extractor')
lathe([(.132,7.312),(.167,7.353),(.167,7.63),(.143,7.67),(.143,7.711),(.122,7.765),(.111,7.777),(.108,7.312),(.132,7.312)],(0,0,2.414),'F','y',32)
lathe([(.113,7.762),(.111,7.964),(.095,8.004),(.066,8.004),(.066,7.762),(.113,7.762)],(0,0,2.414),'B','y',32)
for y in [7.363,7.579]:
 lathe([(.17,y),(.17,y+.042),(.159,y+.042),(.159,y),(.17,y)],(0,0,2.414),'D','y',32)
# Radial hexapod. Local +X follows the spoke in plan. +Y is the hinge axis.
for side,s in [('L',-1),('R',1)]:
 for code,base,theta,l,r in [('F',(.946,1.267,1.134),49.7,1.722,3.471),('M',(1.033,.017,1.123),-9.85,1.095,1.799),('R',(.944,-1.205,1.134),-49.2,1.732,3.462)]:
  leg=code+side
  base=base[0]*s,base[1],base[2]
  angle=theta if s==1 else 180-theta
  post=rot(0,0,angle)+pos(base)
  az=radians(angle)
  def point(t,h):return [base[0]+t*cos(az),base[1]+t*sin(az),h]
  h=(1.68 if code=='M' else 1.856)-base[2];z=-base[2];k=l
  tag='Leg_'+leg+'_'
  hinges[leg]=[base,point(.342,base[2]),point(l,h+base[2]),point(r,0)]
  group(tag+'Coxa')
  lathe([(.214,-.262),(.29,-.21),(.29,-.148),(.259,-.122),(.259,.15),(.275,.18),(.275,.215),(.207,.23)],(0,0,0),'F','z',28,post)
  box((.425,.383,.327),(.198,0,.005),'A',.051,post=post)
  cyl(.204,.496,(.342,0,0),'D','y',24,post)
  for t in [-1,1]:
   cyl(.14,.035,(.342,t*.259,0),'F','y',20,post)
   bolt((.342,t*.285,0),.068,'y',post)
  group(tag+'Femur')
  xz([(.404,-.082),(.54,-.119),(l-.28,h-.258),(l-.116,h-.149),(l-.102,h+.106),(l-.25,h+.128),(.495,.19),(.404,.136)],-.171,.171,'F',post)
  xz([(.38,.052),(.525,-.05),(l-.334,h-.208),(l-.15,h-.127),(l-.124,h+.078),(l-.23,h+.176),(.552,.278),(.407,.25)],-.199,.199,'A',post)
  for t in [-1,1]:
   xz([(.57,.104),(l-.334,h-.102),(l-.334,h+.03),(.57,.21)],t*.206-.009,t*.206+.009,'D',post)
   bolt((.616,.224*t,.166),.029,'y',post)
  # Exposed ram between the hip and knee
  u=atan2(h-.146,l-.681)
  for off,sz,rad,cl in [(.21,.435,.048,'D'),(.5,.31,.033,'S')]:
   if code=='M':off*=.61;sz*=.61
   cyl(rad,sz,(0,0,0),cl,'x',12,rot(0,-degrees(u))+pos((.477+off*cos(u),0,-.116+off*sin(u)))+post)
  group(tag+'Knee_Joint')
  lathe([(.135,-.326),(.171,-.303),(.171,-.262),(.224,-.232),(.224,.232),(.171,.262),(.171,.303),(.135,.326)],(k,0,h),'F','y',24,post)
  for t in [-1,1]:
   cyl(.133,.027,(k,t*.334,h),'D','y',20,post)
   bolt((k,t*.353,h),.075,'y',post)
   for i in range(6):
    a=pi*i/3
    bolt((k+.184*cos(a),t*.247,h+.184*sin(a)),.021,'y',post)
  group(tag+'Tibia')
  # Claw sole is razor thin, inboard of the projecting outer shin.
  ratio=(r-k)/1.68
  def shin(rows,m):
   armor([(v,k+(x*ratio),0,width*ratio,d,min(width*ratio*.32,c)) for v,x,width,d,c in rows],m,post)
  shin([(z+.126,1.815,.172,.12,.021),(z+.235,1.701,.232,.185,.041),(z+.86,.905,.42,.33,.083),(h-.162,.21,.449,.387,.066),(h+.047,.022,.278,.303,.052)],'F')
  shin([(z,1.68,.009,.025,.002),(z+.022,1.73,.168,.092,.019),(z+.155,1.861,.211,.145,.034),(z+.23,1.805,.188,.169,.028)],'D')
  shin([(z+.134,2.052,.065,.057,.015),(z+.20,1.959,.24,.122,.025),(z+.877,1.079,.545,.421,.081),(h-.094,.313,.552,.54,.088),(h+.168,.189,.303,.38,.064)],'A')
  shin([(z+.164,2.052,.057,.048,.009),(z+.865,1.311,.092,.243,.031),(h-.056,.545,.127,.326,.047),(h+.16,.323,.082,.226,.025)],'B')
  for t in [-1,1]:
   cyl(.07,.033,(r+.116*ratio,t*.092,z+.199),'F','y',16,post)
   bolt((r+.116*ratio,t*.11,z+.199),.035,'y',post)
  # Carbon blade edge and pinned reinforcement strip
  for t in [-1,1]:
   for i in range(3):
    bolt((k+(.41+i*.09)*ratio,t*(.269-.007*i),h-.23-i*.086),.023,'y',post)
  group(tag+'Armor_Cap')
  shin([(h-.173,.192,.316,.569,.085),(h+.094,.102,.41,.553,.067),(h+.205,.125,.301,.402,.026)],'B')
  for t in [-1,1]:
   bolt((k+.19*ratio,t*.284,h-.048),.03,'y',post)
  for t in [-1,1]:bolt((k+.113,t*.157,h+.205),.021,'z',post)
  box((.143,.254,.017),(k+.12,0,h+.207),'D',.004,post=post)
out.append('pivot("center")')
Path('lowe.sculta').write_text('\n'.join(out)+'\n')
Path('cad.json').write_text(json.dumps(dict(owners=owners,hinges=hinges),indent=2))
print(len(owners),'solids,',len(set(owners.values())),'assemblies')
