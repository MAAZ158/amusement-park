import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
parts.append(K.tube('torso',[(0,0.0,0.07),(0,0.0,0.25),(0,0.0,0.5),(0,-0.01,0.72),(0,-0.02,0.86)],[(0.1,0.09),(0.19,0.17),(0.215,0.185),(0.15,0.13),(0.085,0.085)]))
parts.append(K.blob('head',(0,-0.04,0.95),(0.095,0.105,0.1)))
parts.append(K.blob('tail',(0,0.15,0.2),(0.05,0.1,0.04)))
bones=[('Body',(0,0.02,0.25),(0,0,0.7),None),('Head',(0,-0.01,0.78),(0,-0.05,0.98),'Body'),('Tail',(0,0.1,0.22),(0,0.22,0.15),'Body')]
det=[]
for s,S in ((1,'L'),(-1,'R')):
    det+=eye_set(s,(0.07,-0.11,0.98),(0.016,0.014,0.018),iris=2,hl=True)
    det.append((K.blob('flip',(0.215*s,0.0,0.55),(0.028,0.085,0.2),rot=(0,0,-14*s),seg=14,rings=10),17 if s>0 else 18))
    det.append((K.blob('foot',(0.085*s,-0.07,0.025),(0.055,0.09,0.022),seg=10,rings=6),19 if s>0 else 20))
    bones+=[('Wing'+S,(0.16*s,0.0,0.7),(0.26*s,0.0,0.4),'Body'),('Foot'+S,(0.07*s,0.0,0.14),(0.07*s,-0.1,0.02),'Body')]
det.append((K.tube('beak',[(0,-0.13,0.95),(0,-0.195,0.925),(0,-0.255,0.89)],[(0.026,0.022),(0.02,0.016),(0.009,0.007)],sides=8),21))
ov={1:'Head',2:'Head',15:'Head',21:'Head',17:'WingL',18:'WingR',19:'FootL',20:'FootR'}
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*30); n2=vnoise(P_*70)
    black=hexc('#1c2024'); white=hexc('#f7f5ee'); 
    c=np.tile(black,(len(P_),1)); c=lerp(c,hexc('#2c3238'),smooth(0.4,0.9,n)*0.6)
    front=smooth(0.1,-0.5,N[:,1])*smooth(0.7,0.55,z)    # belly front white
    sidew=smooth(0.12,0.06,np.abs(x))
    belly=np.clip(front*1.0,0,1)*(z<0.76); c=lerp(c,white,belly)
    nk=smooth(0.62,0.74,z)*smooth(0.97,0.85,z)*smooth(0.12,0.04,np.abs(x))*smooth(0.2,-0.2,N[:,1]*-1+0)
    c=lerp(c,hexc('#f2c230'),smooth(0.7,0.76,z)*smooth(0.84,0.78,z)*(N[:,1]<0.3)*0.9)   # yellow collar
    ear=smooth(0.04,0.065,np.abs(x))*smooth(0.12,0.08,np.abs(x))*smooth(0.9,0.94,z)*smooth(0.98,0.94,z)
    c=lerp(c,hexc('#f0b020'),np.where(z>0.84,smooth(0.05,0.08,np.abs(x))*smooth(0.12,0.09,np.abs(x))*smooth(-0.02,-0.06,y)*smooth(0.97,0.92,z),0))
    c=lerp(c,black,smooth(0.84,0.93,z)*smooth(0.07,0.03,np.abs(x))*0+0)
    return c*(0.95+0.1*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#2a1a10',2:'#0a0808',17:'#1c2024',18:'#1c2024',19:'#e8782a',20:'#e8782a',21:'#2a2a30'})
K.build('Penguin',parts,det,col,REG,bones,overrides=ov,scale=SCALE*1.2,target_tris=1800,voxel=0.015,smooth_iter=10,tex=512)
