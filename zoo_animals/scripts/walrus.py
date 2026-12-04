import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
body=[(0,-1.25,0.55),(0,-0.5,0.66),(0,0.4,0.6),(0,1.2,0.38),(0,1.75,0.22)]
rad=[(0.5,0.48),(0.62,0.58),(0.62,0.56),(0.45,0.38),(0.25,0.2)]
parts.append(K.tube('body',body,rad))
parts.append(K.blob('head',(0,-1.42,0.66),(0.32,0.34,0.32)))
parts.append(K.blob('pad',(0,-1.72,0.54),(0.29,0.15,0.2)))
parts.append(K.blob('chin',(0,-1.62,0.35),(0.18,0.2,0.1)))
for s,S in ((1,'L'),(-1,'R')):
    parts.append(K.tube('ffl',[(0.5*s,-0.8,0.26),(0.85*s,-0.62,0.13),(1.12*s,-0.4,0.07)],[(0.18,0.09),(0.15,0.06),(0.1,0.04)]))
    parts.append(K.tube('bfl',[(0.22*s,1.5,0.22),(0.42*s,1.95,0.1),(0.52*s,2.35,0.05)],[(0.14,0.07),(0.2,0.04),(0.26,0.03)]))
bones=[('Hips',(0,1.5,0.4),(0,0.7,0.58),None),('Spine',(0,0.7,0.58),(0,-0.9,0.62),'Hips'),('Neck',(0,-0.9,0.62),(0,-1.35,0.64),'Spine'),('Head',(0,-1.35,0.64),(0,-1.8,0.52),'Neck')]
for s,S in ((1,'L'),(-1,'R')):
    bones+=[('FFlipper'+S+'_Upper',(0.5*s,-0.8,0.28),(0.85*s,-0.62,0.13),'Spine'),('FFlipper'+S+'_Tip',(0.85*s,-0.62,0.13),(1.15*s,-0.38,0.07),'FFlipper'+S+'_Upper'),
            ('RFlipper'+S+'_Upper',(0.22*s,1.5,0.22),(0.42*s,1.95,0.1),'Hips'),('RFlipper'+S+'_Tip',(0.42*s,1.95,0.1),(0.55*s,2.4,0.05),'RFlipper'+S+'_Upper')]
det=[]
for s in (1,-1):
    det+=eye_set(s,(0.27,-1.62,0.76),(0.035,0.03,0.035))
    det.append((K.tube('tusk',[(0.15*s,-1.75,0.42),(0.17*s,-1.83,0.22),(0.18*s,-1.86,0.07)],[0.05,0.042,0.022],sides=10),13))
    det.append((K.blob('nostril',(0.07*s,-1.87,0.64),(0.03,0.016,0.02),seg=8,rings=6),2))
    for k in range(7):
        a=k/6.0
        det+=[(K.tube('wh',[(0.05*s+0.012*k*s,-1.82,0.5-0.02*k%0.08),(0.14*s+0.02*k*s,-1.9,0.48-0.03*(k%3)),(0.19*s+0.03*k*s,-1.93,0.46-0.04*(k%3))],[0.006,0.005,0.003],sides=4),9)]
ov={1:'Head',2:'Head',9:'Head',13:'Head',15:'Head'}
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*4); n2=vnoise(P_*20); n3=vnoise(P_*np.array([8,26,8]))
    c=np.tile(hexc('#8a6446'),(len(P_),1))
    c=lerp(c,hexc('#a77a58'),smooth(0.4,0.8,n)*0.8)
    c=lerp(c,hexc('#c98f78'),smooth(0.55,0.9,n2)*0.35)          # pink blotches
    f1,f2=K.cellular(P_,7.0); c=lerp(c,hexc('#6b4a33'),smooth(0.05,0.0,f2-f1)*0.5)   # wrinkles
    belly=smooth(-0.2,-0.8,N[:,2]); c=lerp(c,hexc('#b8906c'),belly*0.5)
    pad=smooth(-1.65,-1.78,y)*smooth(0.75,0.5,z); c=lerp(c,hexc('#d6b79a'),pad*0.8)
    fl=(np.abs(x)>0.45)|(y>1.5); c=lerp(c,hexc('#6e4d38'),fl*0.5)
    return c*(0.95+0.1*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#2a1a10',13:'#f1e8d2',9:'#e8dcc4'})
K.build('Walrus',parts,det,col,REG,bones,overrides=ov,scale=SCALE,target_tris=4800,voxel=0.045)
