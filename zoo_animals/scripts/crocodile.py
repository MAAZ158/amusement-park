import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
parts=[]
parts.append(K.tube('body',[(0,-0.55,0.19),(0,-0.1,0.22),(0,0.5,0.22),(0,1.0,0.19)],[(0.2,0.15),(0.26,0.17),(0.25,0.17),(0.19,0.14)]))
parts.append(K.tube('snout',[(0,-0.5,0.18),(0,-0.8,0.15),(0,-1.1,0.13),(0,-1.4,0.115),(0,-1.58,0.11)],[(0.2,0.11),(0.19,0.09),(0.16,0.075),(0.14,0.066),(0.13,0.062)]))
parts.append(K.blob('snoutbulb',(0,-1.6,0.125),(0.13,0.06,0.055)))
tail,tb=K.tail_chain('Tail',[(0,1.0,0.19),(0,1.5,0.17),(0,2.0,0.13),(0,2.5,0.095),(0,2.95,0.065),(0,3.3,0.04)],[(0.19,0.14),(0.15,0.13),(0.12,0.1),(0.085,0.07),(0.055,0.045),(0.025,0.02)])
parts.append(tail)
bones=[('Hips',(0,0.9,0.2),(0,0.4,0.21),None),('Spine',(0,0.4,0.21),(0,-0.45,0.2),'Hips'),('Head',(0,-0.5,0.18),(0,-1.6,0.12),'Spine')]+tb
for s,S in ((1,'L'),(-1,'R')):
    parts.append(K.tube('fl',[(0.24*s,-0.3,0.17),(0.4*s,-0.38,0.1),(0.46*s,-0.5,0.035)],[0.07,0.055,0.045]))
    parts.append(K.blob('fpaw',(0.47*s,-0.56,0.02),(0.07,0.1,0.02)))
    parts.append(K.tube('bl',[(0.25*s,0.75,0.17),(0.42*s,0.8,0.1),(0.46*s,0.72,0.035)],[0.08,0.06,0.05]))
    parts.append(K.blob('bpaw',(0.47*s,0.67,0.02),(0.075,0.11,0.02)))
    bones+=[('F'+S+'_Upper',(0.24*s,-0.3,0.17),(0.4*s,-0.38,0.1),'Spine'),('F'+S+'_Lower',(0.4*s,-0.38,0.1),(0.46*s,-0.5,0.035),'F'+S+'_Upper'),('F'+S+'_Paw',(0.46*s,-0.5,0.035),(0.47*s,-0.65,0.02),'F'+S+'_Lower'),
            ('B'+S+'_Thigh',(0.25*s,0.75,0.17),(0.42*s,0.8,0.1),'Hips'),('B'+S+'_Shin',(0.42*s,0.8,0.1),(0.46*s,0.72,0.035),'B'+S+'_Thigh'),('B'+S+'_Paw',(0.46*s,0.72,0.035),(0.47*s,0.58,0.02),'B'+S+'_Shin')]
det=[]
for s in (1,-1):
    det.append((K.blob('eyeb',(0.1*s,-0.7,0.3),(0.055,0.06,0.05),seg=12,rings=8),0))
    det.append((K.blob('eye',(0.105*s,-0.7,0.325),(0.032,0.034,0.026),seg=12,rings=8),1))
    det.append((K.blob('pupil',(0.105*s,-0.715,0.335),(0.007,0.016,0.018),seg=8,rings=6),2))
    det.append((K.blob('nostril',(0.04*s,-1.64,0.16),(0.014,0.012,0.01),seg=6,rings=4),2))
    for k in range(9):
        y=-0.65-k*0.105; w=0.185-k*0.0115
        det.append((K.blob('tooth',(w*0.93*s,y,0.112-k*0.004),(0.008,0.009,0.02),seg=5,rings=3),5))
        det.append((K.blob('tooth',(w*0.9*s,y-0.04,0.07-k*0.004),(0.008,0.009,0.017),seg=5,rings=3),5))
    for k in range(3): 
        det.append((K.blob('claw',((0.47+(k-1)*0.04)*s,-0.64,0.015),(0.01,0.02,0.008),seg=5,rings=3),5))
for k in range(14):
    y=-0.35+k*0.16; z=0.205+0.0*k
    for s in (1,-1):
        det.append((K.blob('scute',(0.05*s,y,0.235-0.0*k) if y<1.0 else (0.04*s,y,0.18-0.03*(y-1.0)),(0.045,0.05,0.035),seg=6,rings=4),0))
for k in range(8):
    y=1.0+k*0.25
    for s in (1,-1): det.append((K.blob('tscute',(0.03*s,y,0.18-0.0*k-max(0,(y-1.0))*0.04+0.0),(0.03,0.07,0.04-0.003*k),seg=5,rings=3),0))
ov={1:'Head',2:'Head',5:'Head',15:'Head'}
def col(P_,N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*6); n2=vnoise(P_*50)
    f1,f2=K.cellular(P_,26.0); sc=smooth(0.0,0.012,(f2-f1))
    c=np.tile(hexc('#5b7040'),(len(P_),1)); c=lerp(c,hexc('#738a4c'),smooth(0.4,0.8,n)*0.8)
    c=lerp(c,hexc('#2f3f22'),(1-sc)*0.55)
    bands=smooth(0.2,0.5,np.sin(y*14+n*2))*smooth(1.2,1.8,y); c=lerp(c,hexc('#2b3820'),bands*0.6)
    belly=smooth(-0.25,-0.75,N[:,2]); c=lerp(c,hexc('#d9d4a2'),belly*0.9)
    jaw=smooth(-0.6,-0.9,y)*smooth(0.08,0.05,z)*0.0
    c=lerp(c,hexc('#c8c690'),smooth(0.0,-0.5,N[:,2])*smooth(-0.55,-1.0,y)*0.6)
    return c*(0.93+0.14*n2)[:,None]
REG=dict(BASE_REG); REG.update({1:'#e8c230',5:'#f1ecd8'})
K.build('Crocodile',parts,det,col,REG,bones,overrides=ov,scale=SCALE,target_tris=4200,voxel=0.022,smooth_iter=8)
