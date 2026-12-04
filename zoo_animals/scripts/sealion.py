import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
body=[(0,1.0,0.18),(0,0.45,0.26),(0,-0.05,0.38),(0,-0.4,0.58),(0,-0.55,0.82)]
rad=[(0.1,0.09),(0.22,0.2),(0.29,0.26),(0.22,0.22),(0.15,0.15)]
parts.append(K.tube('body',body,rad))
parts.append(K.blob('head',(0,-0.68,0.93),(0.125,0.16,0.12)))
parts.append(K.blob('snout',(0,-0.88,0.88),(0.075,0.14,0.07)))
parts.append(K.blob('crest',(0,-0.66,1.02),(0.07,0.11,0.06)))
for s in (1,-1):
    parts.append(K.tube('ffl',[(0.27*s,-0.3,0.4),(0.5*s,-0.34,0.2),(0.66*s,-0.4,0.06)],[(0.13,0.055),(0.14,0.045),(0.15,0.03)]))
    parts.append(K.tube('rfl',[(0.04*s,1.0,0.16),(0.16*s,1.35,0.08),(0.28*s,1.65,0.04)],[(0.07,0.03),(0.13,0.02),(0.17,0.014)]))
bones=[('Hips',(0,1.0,0.18),(0,0.4,0.28),None),('Spine1',(0,0.4,0.28),(0,-0.05,0.4),'Hips'),('Spine2',(0,-0.05,0.4),(0,-0.4,0.58),'Spine1'),('Neck',(0,-0.4,0.58),(0,-0.58,0.86),'Spine2'),('Head',(0,-0.58,0.86),(0,-0.95,0.88),'Neck')]
for s,S in ((1,'L'),(-1,'R')):
    bones+=[('Flipper'+S+'_Upper',(0.27*s,-0.3,0.4),(0.5*s,-0.34,0.2),'Spine2'),('Flipper'+S+'_Tip',(0.5*s,-0.34,0.2),(0.7*s,-0.42,0.05),'Flipper'+S+'_Upper'),
            ('Rear'+S+'_Upper',(0.04*s,1.0,0.16),(0.16*s,1.35,0.08),'Hips'),('Rear'+S+'_Tip',(0.16*s,1.35,0.08),(0.3*s,1.68,0.04),'Rear'+S+'_Upper')]
det=[]
for s in (1,-1):
    det+=eye_set(s,(0.085,-0.8,0.98),(0.03,0.028,0.032))
    det.append((K.blob('ear',(0.13*s,-0.64,0.93),(0.02,0.035,0.045),seg=10,rings=6),8))
    det.append((K.blob('nostril',(0.02*s,-1.02,0.895),(0.012,0.009,0.01),seg=6,rings=4),2))
    det+=whiskers(s,(0.035,-0.97,0.86),n=5,length=0.22,spread=0.05,drop=0.014,th=0.0035)
det.append((K.blob('nose',(0,-1.025,0.9),(0.032,0.02,0.026),seg=8,rings=6),3))
ov={1:'Head',2:'Head',3:'Head',8:'Head',9:'Head',15:'Head'}
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*5); n2=vnoise(P_*40)
    c=np.tile(hexc('#6e4a30'),(len(P_),1)); c=lerp(c,hexc('#8a6040'),smooth(0.4,0.8,n)*0.8)
    c=lerp(c,hexc('#a0784f'),smooth(-0.1,-0.7,N[:,2])*0.5)
    c=lerp(c,hexc('#a88860'),smooth(-0.78,-0.9,y)*0.8*smooth(0.8,1.0,z))          # lighter muzzle
    c=lerp(c,hexc('#4b3222'),(np.abs(x)>0.3)*0.5+(y>1.1)*0.4)                     # dark flippers
    c=lerp(c,hexc('#9a7248'),smooth(0.97,1.05,z)*0.6)                              # crest
    return c*(0.95+0.1*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#150f0c',3:'#121010',8:'#3a2616',9:'#f1ead8'})
K.build('SeaLion',parts,det,col,REG,bones,overrides=ov,scale=SCALE*1.2,target_tris=3800,voxel=0.025,tex=512)
