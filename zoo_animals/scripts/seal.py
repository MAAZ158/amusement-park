import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
body=[(0,-0.65,0.2),(0,-0.3,0.27),(0,0.2,0.28),(0,0.65,0.2),(0,1.0,0.12)]
parts.append(K.tube('body',body,[(0.15,0.14),(0.24,0.21),(0.25,0.22),(0.2,0.17),(0.1,0.08)]))
parts.append(K.blob('head',(0,-0.85,0.27),(0.12,0.15,0.115)))
parts.append(K.blob('snout',(0,-1.0,0.24),(0.07,0.08,0.055)))
for s in (1,-1):
    parts.append(K.tube('ffl',[(0.19*s,-0.4,0.13),(0.3*s,-0.3,0.06),(0.38*s,-0.2,0.035)],[(0.06,0.03),(0.06,0.02),(0.05,0.012)]))
    parts.append(K.tube('rfl',[(0.04*s,0.95,0.11),(0.16*s,1.25,0.06),(0.26*s,1.5,0.035)],[(0.07,0.03),(0.12,0.02),(0.15,0.012)]))
bones=[('Hips',(0,0.95,0.15),(0,0.4,0.24),None),('Spine1',(0,0.4,0.24),(0,-0.1,0.28),'Hips'),('Spine2',(0,-0.1,0.28),(0,-0.6,0.24),'Spine1'),('Head',(0,-0.65,0.25),(0,-1.04,0.24),'Spine2')]
for s,S in ((1,'L'),(-1,'R')):
    bones+=[('Flipper'+S+'_Upper',(0.19*s,-0.4,0.13),(0.3*s,-0.3,0.06),'Spine2'),('Flipper'+S+'_Tip',(0.3*s,-0.3,0.06),(0.4*s,-0.18,0.03),'Flipper'+S+'_Upper'),
            ('Rear'+S+'_Upper',(0.04*s,0.95,0.11),(0.16*s,1.25,0.06),'Hips'),('Rear'+S+'_Tip',(0.16*s,1.25,0.06),(0.28*s,1.52,0.035),'Rear'+S+'_Upper')]
det=[]
for s in (1,-1):
    det+=eye_set(s,(0.075,-0.93,0.31),(0.03,0.026,0.032))
    det.append((K.blob('nostril',(0.018*s,-1.075,0.255),(0.012,0.008,0.01),seg=6,rings=4),2))
    det+=whiskers(s,(0.03,-1.04,0.23),n=4,length=0.16,spread=0.04,drop=0.012,th=0.003)
    for k in range(3): det.append((K.blob('claw',((0.34+k*0.03)*s,-0.2+k*0.03,0.03),(0.008,0.015,0.006),seg=6,rings=4),5))
det.append((K.blob('nose',(0,-1.075,0.265),(0.03,0.018,0.024),seg=8,rings=6),3))
ov={1:'Head',2:'Head',3:'Head',9:'Head',15:'Head'}
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*8); n2=vnoise(P_*40)
    c=np.tile(hexc('#7d8386'),(len(P_),1)); c=lerp(c,hexc('#9aa0a0'),smooth(0.4,0.8,n)*0.6)
    f1,f2=K.cellular(P_*np.array([1,1,1.6]),11.0); idv=K.cell_id(P_,11.0)
    spots=smooth(0.045,0.03,f1)*smooth(0.35,0.7,idv)
    c=lerp(c,hexc('#4e5558'),spots*0.9*smooth(0.1,0.18,z))
    c=lerp(c,hexc('#cfccc2'),smooth(-0.1,-0.7,N[:,2])*0.85)
    c=lerp(c,hexc('#6a7073'),(y>0.95)*0.5)
    return c*(0.95+0.1*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#12100f',3:'#121010',5:'#2a2420',9:'#f4f1e6'})
K.build('Seal',parts,det,col,REG,bones,overrides=ov,scale=SCALE*1.3,target_tris=3200,voxel=0.02,smooth_iter=12,tex=512)
