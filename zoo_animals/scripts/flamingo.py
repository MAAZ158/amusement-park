import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
parts.append(K.blob('body',(0,0.02,0.64),(0.155,0.28,0.15)))
neck=[(0,-0.22,0.72),(0,-0.3,0.95),(0,-0.18,1.13),(0,-0.27,1.31),(0,-0.43,1.38)]
nt,nb=K.tail_chain('Neck',neck,[0.052,0.04,0.034,0.03,0.03],parent='Body')
parts.append(nt)
parts.append(K.blob('head',(0,-0.46,1.38),(0.048,0.055,0.044)))
parts.append(K.blob('tail',(0,0.3,0.6),(0.07,0.12,0.05)))
bones=[('Body',(0,0.2,0.64),(0,-0.15,0.68),None)]+nb+[('Head',(0,-0.43,1.38),(0,-0.55,1.34),'Neck4')]
bones=[b if b[0]!='Neck1' else ('Neck1',b[1],b[2],'Body') for b in bones]
det=[]
for s,S in ((1,'L'),(-1,'R')):
    det+=eye_set(s,(0.04,-0.46,1.395),(0.014,0.012,0.014),iris=1)
    leg=[(0.06*s,0.05,0.56),(0.06*s,0.09,0.3),(0.06*s,0.02,0.04)]
    det.append((K.tube('leg',[(0.06*s,0.05,0.56),(0.065*s,0.09,0.3)],[0.012,0.011],sides=6),19))
    det.append((K.tube('shin',[(0.065*s,0.09,0.3),(0.06*s,0.05,0.03)],[0.01,0.009],sides=6),19))
    det.append((K.blob('knee',(0.065*s,0.09,0.3),(0.018,0.018,0.018),seg=8,rings=6),19))
    for k in range(3):
        det.append((K.tube('toe',[(0.06*s,0.05,0.02),((0.06+(k-1)*0.03)*s,-0.06,0.012)],[0.008,0.006],sides=5),19))
    det.append((K.blob('wing',(0.145*s,0.07,0.66),(0.022,0.24,0.12),rot=(-6,0,-6*s),seg=14,rings=10),0))
    det.append((K.blob('wtip',(0.13*s,0.3,0.55),(0.02,0.08,0.045),rot=(-12,0,-6*s),seg=10,rings=6),21))
bill=[(0,-0.5,1.375),(0,-0.57,1.355),(0,-0.62,1.3),(0,-0.63,1.25)]
det.append((K.tube('bill',bill,[(0.028,0.02),(0.026,0.018),(0.02,0.014),(0.013,0.009)],sides=8),22))
det.append((K.tube('billtip',[(0,-0.62,1.3),(0,-0.635,1.255),(0,-0.63,1.235)],[(0.018,0.013),(0.012,0.009),(0.007,0.005)],sides=8),23))
for s in (1,-1):
    pass
# wing bones
bones+=[('WingL',(0.12,0.2,0.74),(0.16,0.3,0.55),'Body'),('WingR',(-0.12,0.2,0.74),(-0.16,0.3,0.55),'Body')]
for s,S in ((1,'L'),(-1,'R')):
    bones+=[('Leg'+S+'_Upper',(0.06*s,0.05,0.56),(0.065*s,0.09,0.3),'Body'),('Leg'+S+'_Lower',(0.065*s,0.09,0.3),(0.06*s,0.05,0.03),'Leg'+S+'_Upper'),('Foot'+S,(0.06*s,0.05,0.03),(0.06*s,-0.06,0.012),'Leg'+S+'_Lower')]
ov={1:'Head',2:'Head',15:'Head',22:'Head',23:'Head'}
PINK=hexc('#f77f98'); LIGHT=hexc('#fcb0be'); BLK=hexc('#1a1416')
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*22); n2=vnoise(P_*60)
    c=np.tile(PINK,(len(P_),1)); c=lerp(c,LIGHT,smooth(0.3,0.8,n)*0.7)
    neck=(z>0.8); c=lerp(c,hexc('#f58aa0'),neck*0.5)
    feather=np.abs(np.sin(y*70+z*25+n*3)); c=lerp(c,LIGHT,smooth(0.85,1.0,feather)*0.5*(np.abs(x)>0.1))
    face=smooth(-0.47,-0.5,y)*(z>1.3); c=lerp(c,hexc('#f3a0ae'),face*0.8)
    return c*(0.95+0.1*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#f2d24a',19:'#e86a86',21:'#1a1416',22:'#f4d9cf',23:'#161012'})
K.build('Flamingo',parts,det,col,REG,bones,overrides=ov,scale=SCALE*1.15,target_tris=2000,voxel=0.011,smooth_iter=8,power=5.0,tex=512)
