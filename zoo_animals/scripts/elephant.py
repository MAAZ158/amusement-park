import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
P = dict(chest_y=-0.9, hip_y=1.0, back_z=2.1, tw=0.62, th=0.78, rump=0.3, fx=0.42, bx=0.42,
         f_z=[1.5,0.8,0.22], b_z=[1.5,0.85,0.5,0.2], f_r=(0.27,0.235,0.21), b_r=(0.29,0.25,0.22),
         paw=(0.23,0.27,0.12,0.1), fl_y=-0.55, bl_y=0.75, straight=True)
parts, bones = K.quad(P)
parts.append(K.tube('neck', [(0,-0.85,2.1),(0,-1.3,2.15)], [(0.5,0.55),(0.48,0.52)]))
parts.append(K.blob('head', (0,-1.6,2.15), (0.46,0.5,0.52)))
parts.append(K.blob('dome', (0,-1.5,2.5), (0.38,0.34,0.3)))
for s in (1,-1): parts.append(K.blob('cheek', (0.3*s,-1.85,1.95), (0.2,0.22,0.22)))
trunk_pts = [(0,-1.95,1.95),(0,-2.2,1.45),(0,-2.38,0.95),(0,-2.5,0.62),(0,-2.62,0.42)]
trunk, trb = K.tail_chain('Trunk', trunk_pts, [(0.24,0.26),(0.2,0.2),(0.16,0.16),(0.125,0.125),(0.09,0.09)], parent='Head')
parts.append(trunk)
tail, tb = K.tail_chain('Tail', [(0,1.2,2.0),(0,1.33,1.45),(0,1.33,0.95),(0,1.33,0.75)], [0.07,0.05,0.045,0.04])
parts.append(tail); parts.append(K.blob('tuft', (0,1.33,0.68), (0.06,0.06,0.1)))
bones += [('Neck',(0,-0.85,2.1),(0,-1.3,2.15),'Spine'),('Head',(0,-1.3,2.15),(0,-1.9,2.1),'Neck')] + trb + tb
bones += [('EarL',(0.5,-1.3,2.3),(0.95,-1.25,2.1),'Head'),('EarR',(-0.5,-1.3,2.3),(-0.95,-1.25,2.1),'Head')]
det = []
for s in (1,-1):
    det += eye_set(s, (0.34,-1.85,2.28), (0.035,0.03,0.035), iris=1)
    det.append((K.blob('ear', (0.7*s,-1.3,2.1), (0.05,0.4,0.5), rot=(0,0,-28*s), seg=18, rings=12), 11 if s>0 else 12))
    det.append((K.tube('tusk', [(0.2*s,-1.9,1.85),(0.25*s,-2.15,1.68),(0.29*s,-2.42,1.62),(0.31*s,-2.68,1.68),(0.3*s,-2.9,1.82),(0.27*s,-3.02,2.0)], [0.075,0.068,0.058,0.045,0.03,0.015], sides=10), 13))
    for k in range(4):
        det.append((K.blob('nail', ((0.42+(k-1.5)*0.07)*s, -0.97, 0.05), (0.033,0.03,0.03), seg=8, rings=6), 5))
        det.append((K.blob('nail', ((0.42+(k-1.5)*0.07)*s, 0.55, 0.05), (0.033,0.03,0.03), seg=8, rings=6), 5))
ov = {1:'Head',2:'Head',11:'EarL',12:'EarR',13:'Head',15:'Head'}
GRAY=hexc('#7c7771')
def ecol(P_, N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*3); n2=vnoise(P_*np.array([14,14,34])); n3=vnoise(P_*55)
    wr = np.abs(np.sin(z*40 + n2*6)) ; wr = smooth(0.85,1.0,wr)
    f1,f2=K.cellular(P_,9.0); cr=smooth(0.04,0.0,f2-f1)
    col=np.tile(GRAY,(len(P_),1))
    col=lerp(col, hexc('#8f8984'), smooth(0.4,0.8,n)*0.6)
    col=lerp(col, hexc('#5f5a55'), np.clip(wr*0.35+cr*0.4,0,1))
    dirt=smooth(0.9,0.2,z)*smooth(0.3,0.7,n)
    col=lerp(col, hexc('#8c7660'), dirt*0.55)
    under=smooth(-0.2,-0.8,N[:,2]); col=lerp(col, hexc('#b3a8a3'), under*0.5)
    trunk=(y<-1.9)&(z<1.9); tw=np.abs(np.sin((y*0+z*34)+n*2))
    col=lerp(col, hexc('#6a6560'), smooth(0.8,1.0,tw)*trunk*0.5)
    return col*(0.94+0.1*n3)[:,None]
REG = dict(BASE_REG); REG.update({1:'#2a1d14',5:'#d9cfb8',11:'#8f8480',12:'#8f8480',13:'#efe6d0',4:'#b88a88'})
K.build('Elephant', parts, det, ecol, REG, bones, overrides=ov, scale=SCALE, target_tris=7000, voxel=0.05, tex=1024, mult={'EarL':0.01,'EarR':0.01})
