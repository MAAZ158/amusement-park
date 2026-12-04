import sys; sys.path.insert(0, "G:/roblox games/amusement park/zoo_animals/scripts")
from common import *
K.reset()
P = dict(chest_y=-0.6, hip_y=0.55, back_z=0.95, tw=0.45, th=0.46, rump=0.2, fx=0.3, bx=0.3,
         f_z=[0.85,0.5,0.14], b_z=[0.8,0.45,0.3,0.14], f_r=(0.2,0.165,0.135), b_r=(0.23,0.18,0.15),
         paw=(0.16,0.24,0.08,0.12), fl_y=-0.5, bl_y=0.45, straight=True)
parts, bones = K.quad(P)
parts.append(K.tube('neck', [(0,-0.55,1.0),(0,-0.85,1.05)], [(0.32,0.34),(0.3,0.32)]))
parts.append(K.blob('head', (0,-1.12,1.02), (0.25,0.28,0.23)))
parts.append(K.blob('snout', (0,-1.42,0.94), (0.13,0.2,0.105)))
parts.append(K.blob('jaw', (0,-1.38,0.86), (0.1,0.16,0.06)))
parts.append(K.blob('tail', (0,1.0,0.8), (0.1,0.12,0.1)))
bones += [('Neck',(0,-0.55,1.0),(0,-0.85,1.05),'Spine'),('Head',(0,-0.85,1.05),(0,-1.5,0.95),'Neck')]
det = []
for s in (1,-1):
    det += eye_set(s, (0.11,-1.33,1.07), (0.022,0.02,0.022))
    det.append((K.blob('ear', (0.17*s,-1.04,1.25), (0.065,0.04,0.065), seg=12, rings=8), 8))
    det.append((K.blob('earin', (0.17*s,-1.07,1.25), (0.04,0.02,0.04), seg=10, rings=6), 4))
    for k in range(3):
        det.append((K.blob('claw', ((0.3+(k-1)*0.065)*s,-0.84,0.04), (0.017,0.04,0.015), seg=8, rings=6), 5))
        det.append((K.blob('claw', ((0.3+(k-1)*0.065)*s,0.34,0.04), (0.017,0.04,0.015), seg=8, rings=6), 5))
det.append((K.blob('nose', (0,-1.63,0.97), (0.06,0.04,0.045), seg=12, rings=8), 3))
det.append((K.tube('mouth', [(-0.1,-1.52,0.9),(-0.04,-1.6,0.89),(0.04,-1.6,0.89),(0.1,-1.52,0.9)], [0.007]*4, sides=6), 6))
ov = {1:'Head',2:'Head',3:'Head',4:'Head',6:'Head',8:'Head',15:'Head'}
def pcol(P_, N):
    n=vnoise(P_*5); n2=vnoise(P_*30); n3=vnoise(P_*np.array([20,60,20]))
    col=np.tile(hexc('#f5f2ea'),(len(P_),1))
    col=lerp(col, hexc('#e9dfc8'), smooth(0.4,0.8,n)*0.7)      # yellowish
    col=lerp(col, hexc('#d9d3c6'), smooth(0.5,0.9,n3)*0.5)       # fur clumps
    under=smooth(-0.2,-0.8,N[:,2]); col=lerp(col, hexc('#ece6d8'), under*0.6)
    return col*(0.96+0.08*n2)[:,None]
REG = dict(BASE_REG); REG.update({1:'#1a1210',3:'#151010',4:'#d9b0a8',5:'#3a3430',6:'#2a1818',8:'#e6dfd0'})
K.build('PolarBear', parts, det, pcol, REG, bones, overrides=ov, scale=SCALE, target_tris=5000)
