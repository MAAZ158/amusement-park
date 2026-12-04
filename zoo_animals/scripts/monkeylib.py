from common import *
def make(name, variant):
    K.reset()
    P = dict(chest_y=-0.2, hip_y=0.2, back_z=0.35, tw=0.115, th=0.125, rump=0.08, fx=0.1, bx=0.11,
             f_z=[0.3,0.17,0.035], b_z=[0.28,0.19,0.11,0.035], f_r=(0.05,0.04,0.034), b_r=(0.06,0.046,0.036,0.032),
             paw=(0.034,0.05,0.025,0.035), fl_y=-0.17, bl_y=0.17)
    parts, bones = K.quad(P)
    mandrill = variant == 'mandrill'
    hz = 0.47
    parts.append(K.tube('neck', [(0,-0.18,0.42),(0,-0.26,0.46)], [(0.07,0.08),(0.065,0.07)]))
    parts.append(K.blob('head', (0,-0.33,hz), (0.095,0.095,0.095)))
    parts.append(K.blob('face', (0,-0.4,hz-0.02), (0.065,0.065,0.07)))
    parts.append(K.blob('muzzle', (0,-0.45,hz-0.045), (0.05,0.06,0.045) if not mandrill else (0.055,0.1,0.05)))
    for s in (1,-1): parts.append(K.blob('cheek', (0.065*s,-0.38,hz-0.035), (0.04,0.05,0.04)))
    pts = [(0,0.27,0.4),(0,0.48,0.33),(0,0.64,0.4),(0,0.7,0.55),(0,0.62,0.68)] if not mandrill else [(0,0.27,0.38),(0,0.4,0.4),(0,0.5,0.46)]
    rad = [0.032,0.03,0.027,0.024,0.02] if not mandrill else [0.04,0.035,0.03]
    tail, tb = K.tail_chain('Tail', pts, rad)
    parts.append(tail)
    bones += [('Neck',(0,-0.18,0.42),(0,-0.26,0.46),'Spine'),('Head',(0,-0.26,0.46),(0,-0.46,hz-0.04),'Neck')] + tb
    det = []
    for s in (1,-1):
        det += eye_set(s, (0.037,-0.445,hz+0.015), (0.016,0.014,0.016), iris=1)
        det.append((K.blob('ear', (0.1*s,-0.32,hz+0.01), (0.022,0.018,0.035), seg=12, rings=8), 4))
        det.append((K.blob('nostril', (0.014*s,-0.505 if not mandrill else -0.55,hz-0.04), (0.007,0.006,0.006), seg=6, rings=4), 2))
        for k in range(4):
            det.append((K.blob('finger', ((0.1+(k-1.5)*0.012)*s,-0.285,0.012), (0.007,0.025,0.007), seg=6, rings=4), 23))
    det.append((K.tube('mouth', [(-0.03,-0.495,hz-0.065),(0,-0.5,hz-0.07),(0.03,-0.495,hz-0.065)], [0.003]*3, sides=5), 6))
    ov = {1:'Head',2:'Head',4:'Head',6:'Head',9:'Head',15:'Head'}
    ZERO = lambda P_: np.zeros(len(P_))
    if not mandrill:
        def col(P_, N):
            x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*14); n2=vnoise(P_*40); ax=np.abs(x)
            c=np.tile(hexc('#7a5230'),(len(P_),1))
            c=lerp(c, hexc('#946a3e'), smooth(0.4,0.8,n)*0.7)
            chest=smooth(-0.1,-0.22,y)*smooth(0.4,0.3,z); c=lerp(c, hexc('#e2cfa8'), chest*0.85*smooth(0.1,-0.4,N[:,2]*-1+0))
            head=(y<-0.26)
            face=smooth(-0.34,-0.4,y)*smooth(0.07,0.04,ax)*smooth(0.4,0.45,z)*smooth(0.56,0.5,z)
            c=lerp(c, hexc('#ecd6b4'), np.where(head, smooth(-0.33,-0.38,y)*smooth(0.1,0.06,ax),0)*0.95)
            cap=smooth(0.505,0.54,z)*head+smooth(-0.4,-0.33,y)*0  # dark cap on top
            c=lerp(c, hexc('#2b1c12'), cap)
            c=lerp(c, hexc('#e0a898'), smooth(-0.44,-0.5,y)*smooth(0.43,0.4,z)*0.7)   # pink muzzle
            c=lerp(c, hexc('#2a1c12'), smooth(0.07,0.03,z)*0.9)                       # dark hands & feet
            limb=(z<0.28)&(np.abs(y)<0.3); c=lerp(c, hexc('#55361f'), limb*0.4)
            tailc=(y>0.27); c=lerp(c, hexc('#4b2f1a'), tailc*smooth(0.45,0.7,y)*0.7)
            return c*(0.94+0.12*n2)[:,None]
        REG = dict(BASE_REG); REG.update({1:'#2a1a0e',4:'#d8a090',6:'#4a2a22',23:'#2a1c12'})
    else:
        def col(P_, N):
            x,y,z=P_[:,0],P_[:,1],P_[:,2]; n=vnoise(P_*14); n2=vnoise(P_*40); ax=np.abs(x)
            c=np.tile(hexc('#6b6a52'),(len(P_),1))
            c=lerp(c, hexc('#87855f'), smooth(0.4,0.8,n)*0.8)
            c=lerp(c, hexc('#c9c3a4'), smooth(-0.1,-0.45,N[:,2])*0.7*smooth(0.35,0.2,z))   # lighter belly
            head=(y<-0.3)
            bare=np.where(head, smooth(-0.37,-0.42,y)*smooth(0.1,0.05,ax)*smooth(0.38,0.43,z),0)
            c=lerp(c, hexc('#2c2a2e'), bare)                       # dark face
            ridge=np.where(head, smooth(0.085,0.065,ax)*smooth(0.045,0.065,ax)*smooth(-0.41,-0.45,y)*smooth(0.52,0.46,z),0)
            c=lerp(c, hexc('#2f6fd0'), np.where(head, smooth(0.03,0.05,ax)*smooth(0.075,0.055,ax)*smooth(-0.42,-0.46,y)*smooth(0.46,0.42,z)*1.0,0))
            c=lerp(c, hexc('#d62a2a'), np.where(head, smooth(0.022,0.006,ax)*smooth(-0.43,-0.5,y)*smooth(0.52,0.44,z),0))   # red nose stripe
            c=lerp(c, hexc('#e8c24a'), np.where(head, smooth(-0.42,-0.5,y)*smooth(0.4,0.37,z)*smooth(0.1,0.03,ax)*0.9,0))  # beard
            c=lerp(c, hexc('#d62a5a'), smooth(0.34,0.2,y*-1+0)*0.0)
            c=lerp(c, hexc('#d65a90'), smooth(0.3,0.38,y)*smooth(0.45,0.38,z)*(y<0.5)*0.9*(N[:,2]<-0.2))   # bright rump
            c=lerp(c, hexc('#2a2420'), smooth(0.07,0.03,z)*0.9)
            return c*(0.94+0.12*n2)[:,None]
        REG = dict(BASE_REG); REG.update({1:'#3a2410',4:'#9a8a7a',6:'#2a1a1a',23:'#2a2420'})
    K.build(name, parts, det, col, REG, bones, overrides=ov, scale=SCALE*1.6, target_tris=2600, voxel=0.011, smooth_iter=10, tex=512)
