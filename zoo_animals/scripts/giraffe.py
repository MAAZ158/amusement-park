import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
P = dict(chest_y=-0.5, hip_y=0.7, back_z=2.6, tw=0.36, th=0.46, rump=0.2, fx=0.24, bx=0.25,
         f_z=[2.35,1.3,0.12], b_z=[2.25,1.35,0.95,0.11], f_r=(0.17,0.12,0.09), b_r=(0.21,0.14,0.1,0.085),
         paw=(0.095,0.14,0.08,0.1), fl_y=-0.4, bl_y=0.6)
parts, bones = K.quad(P)
nk = [(0,-0.45,2.75),(0,-0.75,3.5),(0,-1.05,4.4),(0,-1.18,5.0)]
parts.append(K.tube('neck', nk, [(0.28,0.34),(0.2,0.26),(0.16,0.21),(0.135,0.17)]))
parts.append(K.tube('mane', [(0,-0.45,2.95),(0,-0.75,3.7),(0,-1.07,4.58),(0,-1.2,5.1)], [(0.025,0.07)]*4, sides=8))
parts.append(K.blob('head', (0,-1.3,5.12), (0.14,0.25,0.16)))
parts.append(K.blob('muzzle', (0,-1.52,5.03), (0.1,0.15,0.1)))
parts.append(K.blob('chin', (0,-1.48,4.95), (0.075,0.12,0.06)))
tail, tb = K.tail_chain('Tail', [(0,0.85,2.3),(0,1.0,1.8),(0,1.05,1.2),(0,1.05,0.7)], [0.05,0.035,0.028,0.025])
parts.append(tail); parts.append(K.blob('tuft', (0,1.05,0.58), (0.06,0.06,0.15)))
bones += [('Neck1',(0,-0.45,2.75),(0,-0.75,3.5),'Spine'),('Neck2',(0,-0.75,3.5),(0,-1.05,4.4),'Neck1'),
          ('Neck3',(0,-1.05,4.4),(0,-1.18,5.0),'Neck2'),('Head',(0,-1.18,5.0),(0,-1.58,5.02),'Neck3')] + tb
det = []
for s in (1,-1):
    det += eye_set(s, (0.12,-1.4,5.17), (0.03,0.035,0.036))
    det.append((K.tube('ossi', [(0.06*s,-1.22,5.22),(0.07*s,-1.2,5.55)], [0.03,0.025], sides=8), 8))
    det.append((K.blob('knob', (0.07*s,-1.2,5.58), (0.04,0.04,0.04), seg=10, rings=8), 8))
    det.append((K.blob('ear', (0.17*s,-1.2,5.16), (0.1,0.04,0.05), rot=(0,0,-8*s), seg=12, rings=8), 16))
    det.append((K.blob('nostril', (0.045*s,-1.65,5.04), (0.02,0.012,0.014), seg=8, rings=6), 2))
    det.append((K.blob('hoof', (0.25*s,-0.5,0.045), (0.075,0.12,0.05), seg=8, rings=6), 5))
    det += whiskers(s, (0.05,-1.62,5.0), n=2, length=0.12)
ov = {1:'Head',2:'Head',8:'Head',9:'Head',15:'Head',16:'Head'}
CREAM=hexc('#f6e6bd'); 
def gcol(P_, N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*8)
    f1,f2=K.cellular(P_*np.array([1,1,0.8]),3.4)
    cid=K.cell_id(P_*np.array([1,1,0.8]),3.4)
    brown=lerp(np.tile(hexc('#b96a22'),(len(P_),1)), hexc('#5e3213'), cid)
    edge=smooth(0.012,0.045,(f2-f1))
    col=lerp(np.tile(CREAM,(len(P_),1)), brown, edge)
    low=smooth(1.2,0.5,z); col=lerp(col, CREAM, low*0.95)
    belly=smooth(-0.2,-0.7,N[:,2])*(z<3.0)
    col=lerp(col,CREAM,belly*0.85)
    mane=smooth(0.8,0.95,N[:,2]*0+ (np.abs(x)<0.04)*1.0)*(y<-0.4)*(z>2.8)
    col=lerp(col,hexc('#4a2a14'),mane*0.7)
    muz=smooth(-1.5,-1.58,y)*smooth(5.1,5.0,z)
    col=lerp(col,hexc('#3b2a22'),muz*0.9)
    face=(y<-1.25)&(z>4.9)
    col=np.where(face[:,None], lerp(CREAM, hexc('#8a5a2d'), smooth(0.5,0.8,n)*0.6), col)
    tuft=smooth(0.8,0.7,z)*(y>0.95)
    col=lerp(col,hexc('#2b1b10'),tuft)
    return col*(0.95+0.1*vnoise(P_*20))[:,None]
REG = dict(BASE_REG); REG.update({1:'#3a2412',5:'#2a2420',8:'#6a4a2c',16:'#7a5230',4:'#e0b0a8'})
K.build('Giraffe', parts, det, gcol, REG, bones, overrides=ov, scale=SCALE, target_tris=6000, voxel=0.04, tex=1024)
