import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
P = dict(chest_y=-0.45, hip_y=0.6, back_z=1.1, tw=0.3, th=0.37, rump=0.2, fx=0.2, bx=0.21,
         f_z=[0.95,0.55,0.1], b_z=[0.95,0.62,0.4,0.1], f_r=(0.135,0.1,0.075), b_r=(0.17,0.115,0.08,0.07),
         paw=(0.075,0.11,0.065,0.08), fl_y=-0.35, bl_y=0.5)
parts, bones = K.quad(P)
parts.append(K.tube('neck', [(0,-0.4,1.2),(0,-0.65,1.5),(0,-0.82,1.62)], [(0.19,0.24),(0.15,0.2),(0.13,0.16)]))
parts.append(K.tube('mane', [(0,-0.4,1.36),(0,-0.62,1.66),(0,-0.8,1.76),(0,-0.9,1.78)], [(0.025,0.06),(0.025,0.07),(0.025,0.07),(0.02,0.05)], sides=8))
parts.append(K.blob('head', (0,-0.95,1.6), (0.12,0.2,0.14)))
parts.append(K.blob('muzzle', (0,-1.12,1.5), (0.095,0.15,0.1)))
parts.append(K.blob('chin', (0,-1.08,1.42), (0.07,0.12,0.06)))
for s in (1,-1): parts.append(K.blob('cheek', (0.09*s,-0.98,1.52), (0.07,0.1,0.09)))
tail, tb = K.tail_chain('Tail', [(0,0.78,1.0),(0,0.92,0.85),(0,0.98,0.6),(0,0.98,0.4)], [0.045,0.035,0.03,0.028])
parts.append(tail); parts.append(K.blob('tuft', (0,0.98,0.3), (0.06,0.06,0.13)))
bones += [('Neck',(0,-0.4,1.2),(0,-0.82,1.62),'Spine'),('Head',(0,-0.82,1.62),(0,-1.25,1.48),'Neck')] + tb
det = []
for s in (1,-1):
    det += eye_set(s, (0.115,-0.99,1.64), (0.022,0.026,0.028))
    det.append((K.blob('ear', (0.075*s,-0.84,1.8), (0.04,0.03,0.11), rot=(0,0,-12*s), seg=12, rings=8), 8))
    det.append((K.blob('earin', (0.075*s,-0.86,1.8), (0.022,0.015,0.08), rot=(0,0,-12*s), seg=10, rings=6), 4))
    det.append((K.blob('nostril', (0.04*s,-1.255,1.52), (0.017,0.012,0.012), seg=8, rings=6), 2))
    det.append((K.blob('hoof', (0.21*s,-0.41,0.04), (0.06,0.1,0.045), seg=8, rings=6), 5))
    det += whiskers(s, (0.04,-1.22,1.46), n=2, length=0.12)
ov = {1:'Head',2:'Head',4:'Head',8:'Head',9:'Head',15:'Head'}
WHITE=hexc('#f4f0e6'); BLK=hexc('#14110f'); BROWN=hexc('#5a4636')
def zcol(P_, N):
    x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*6); n2=vnoise(P_*22); ax=np.abs(x)
    body = np.sin(y*15 + (n-0.5)*3.0 + ((z-1.0)**2)*6) 
    leg = np.sin(z*30 + (n-0.5)*2.5)
    neck = np.sin(y*16 + z*9 + (n-0.5)*2.5)
    head = np.sin(x*45 + y*10 + (n2-0.5)*2)
    g = np.where(z < 0.7, leg, np.where(y < -0.42, np.where(y < -0.85, head, neck), body))
    tailm = (y > 0.7)&(z>0.45)
    st = smooth(-0.05, 0.12, g)
    col = lerp(np.tile(WHITE,(len(P_),1)), BLK, st)
    belly = smooth(-0.3,-0.75,N[:,2])*(z>0.4)
    col = lerp(col, WHITE, belly*0.9)
    muz = smooth(-1.1,-1.18,y)*smooth(1.58,1.5,z)
    col = lerp(col, BROWN, muz*0.85)
    col = lerp(col, BLK, smooth(0.34,0.28,z)*(y>0.9)*0.0)
    tuft = smooth(0.42,0.34,z)*(y>0.9)
    col = lerp(col, BLK, tuft)
    col = lerp(col, BLK, smooth(0.14,0.08,z)*0.6)
    col *= (0.95+0.1*n2)[:,None]
    return col
REG = dict(BASE_REG); REG.update({1:'#2a1a10',4:'#d9a8a0',5:'#2a2420',8:'#14110f'})
K.build('Zebra', parts, det, zcol, REG, bones, overrides=ov, scale=SCALE, target_tris=5200)
