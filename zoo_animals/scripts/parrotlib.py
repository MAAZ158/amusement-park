from common import *
def make(name, variant):
    K.reset()
    parts=[]
    parts.append(K.tube('body',[(0,0.05,0.24),(0,0.0,0.45),(0,-0.03,0.63)],[(0.085,0.1),(0.115,0.14),(0.085,0.09)]))
    parts.append(K.blob('head',(0,-0.07,0.76),(0.088,0.095,0.09)))
    parts.append(K.blob('cheek',(0,-0.11,0.73),(0.07,0.05,0.06)))
    bones=[('Body',(0,0.03,0.3),(0,-0.02,0.62),None),('Head',(0,-0.03,0.64),(0,-0.1,0.78),'Body')]
    tail,tb=K.tail_chain('Tail',[(0,0.1,0.28),(0,0.25,0.15),(0,0.5,0.08),(0,0.8,0.05)],[(0.055,0.02),(0.05,0.016),(0.04,0.012),(0.03,0.008)],parent='Body')
    det=[(tail,0)]; bones+=tb
    det+=[(K.blob('uppermand',(0,-0.15,0.77),(0.04,0.06,0.05)),24)]
    det.append((K.tube('beak',[(0,-0.17,0.79),(0,-0.23,0.77),(0,-0.255,0.72),(0,-0.25,0.675)],[(0.04,0.04),(0.036,0.034),(0.027,0.026),(0.01,0.01)],sides=10),24))
    det.append((K.tube('lower',[(0,-0.16,0.72),(0,-0.22,0.7),(0,-0.235,0.68)],[(0.03,0.02),(0.025,0.018),(0.015,0.012)],sides=8),25))
    for s,S in ((1,'L'),(-1,'R')):
        det+=eye_set(s,(0.065,-0.115,0.775),(0.016,0.016,0.018),iris=1)
        det.append((K.tube('wing',[(0.11*s,-0.03,0.64),(0.125*s,0.08,0.5),(0.118*s,0.22,0.33),(0.1*s,0.3,0.2)],[(0.028,0.07),(0.032,0.09),(0.024,0.07),(0.01,0.02)],sides=10),0))
        det.append((K.tube('leg',[(0.05*s,0.0,0.2),(0.052*s,-0.02,0.04)],[0.013,0.011],sides=6),26))
        for k in range(3): det.append((K.tube('toe',[(0.052*s,-0.02,0.03),((0.052+(k-1)*0.025)*s,-0.09,0.012)],[0.01,0.008],sides=5),26))
        det.append((K.blob('toeb',(0.052*s,0.02,0.025),(0.012,0.04,0.012),seg=6,rings=4),26))
        bones+=[('Wing'+S,(0.1*s,0.0,0.68),(0.13*s,0.12,0.38),'Body'),('Leg'+S,(0.05*s,0.0,0.22),(0.052*s,-0.02,0.03),'Body')]
    ov={1:'Head',2:'Head',15:'Head',24:'Head',25:'Head',26:'Body'}
    RED=hexc('#d8261c'); YEL=hexc('#f2c230'); BLU=hexc('#2a62c8'); GRN=hexc('#3aa34a'); GOLD=hexc('#f0b020'); NAVY=hexc('#2158b8')
    def col(P_,N):
        x,y,z=P_[:,0],P_[:,1],P_[:,2]; ax=np.abs(x); n=vnoise(P_*35); n2=vnoise(P_*80)
        feather=0.88+0.12*np.sin(z*110+n*3)
        if variant=='scarlet':
            c=np.tile(RED,(len(P_),1))
            wing=(ax>0.09)&(z<0.68)&(z>0.28)&(y>-0.08)
            band=wing*smooth(0.5,0.52,z)*smooth(0.58,0.55,z)*0+wing*smooth(0.47,0.5,z)*smooth(0.53,0.5,z)
            c=lerp(c,YEL,wing*smooth(0.52,0.46,z)*smooth(0.4,0.46,z)*0+wing*smooth(0.58,0.54,z)*smooth(0.4,0.48,z))
            c=lerp(c,BLU,wing*smooth(0.42,0.36,z))
            c=lerp(c,hexc('#c01810'),wing*smooth(0.58,0.62,z)*0.5)
            tailm=(y>0.14)
            c=lerp(c,BLU,tailm*smooth(0.3,0.55,y)); c=lerp(c,RED,tailm*smooth(0.4,0.15,y)*0.0)
            c=lerp(c,hexc('#e8e2d6'),smooth(-0.1,-0.13,y)*smooth(0.69,0.72,z)*smooth(0.8,0.74,z)*smooth(0.09,0.05,ax)*0.0)
            face=(y<-0.085)&(z>0.7)&(z<0.82)
            c=lerp(c,hexc('#f1ebe0'),face*smooth(0.08,0.04,ax)*smooth(-0.095,-0.12,y)*smooth(0.7,0.74,z)*smooth(0.82,0.78,z))
            c=lerp(c,hexc('#2b62c8'),smooth(0.5,0.3,z)*(y>0.0)*(ax<0.07)*smooth(0.03,0.1,y)*0.0)
        else:
            c=np.tile(YEL,(len(P_),1)); c=lerp(c,GOLD,smooth(0.35,0.8,n)*0.4)
            back=smooth(0.0,0.9,N[:,1])*smooth(0.0,-0.2,N[:,1]*0)  # back
            c=lerp(c,NAVY,smooth(0.05,0.5,N[:,1])*smooth(0.3,0.45,z)*(z<0.7)*smooth(-0.02,0.02,y))
            wing=(ax>0.09)&(z<0.7)&(z>0.28)&(y>-0.08)
            c=lerp(c,NAVY,wing*0.95)
            c=lerp(c,hexc('#2c8a55'),smooth(0.7,0.76,z)*smooth(0.86,0.8,z)*(y<-0.04)*smooth(0.05,0.0,ax)*0.0)
            c=lerp(c,hexc('#3aa34a'),smooth(0.85,0.78,z)*smooth(0.72,0.78,z)*(y>-0.12)*(y<0.0)*smooth(0.02,0.0,ax)*0.0)
            tailm=(y>0.14); c=lerp(c,NAVY,tailm*smooth(0.12,0.3,y))
            c=lerp(c,GRN,smooth(0.775,0.8,z)*smooth(0.86,0.82,z)*(y>-0.12)*smooth(0.06,0.02,ax)*(N[:,2]>0.3)*0.9)   # green forehead
            face=(y<-0.085)&(z>0.7)&(z<0.82)
            c=lerp(c,hexc('#f1ebe0'),face*smooth(0.08,0.04,ax)*smooth(-0.095,-0.12,y)*smooth(0.7,0.74,z)*smooth(0.82,0.78,z))
            c=lerp(c,hexc('#222222'),smooth(0.69,0.66,z)*smooth(-0.07,-0.1,y)*smooth(0.04,0.0,ax)*0.7*smooth(0.62,0.68,z))
        return c*feather[:,None]*(0.96+0.08*n2)[:,None]
    REG=dict(BASE_REG); REG.update({1:'#f4efe2',24:'#f3ecdc',25:'#2a2624',26:'#9a9490'})
    K.build(name,parts,det,col,REG,bones,overrides=ov,scale=SCALE*1.5,target_tris=2200,voxel=0.012,smooth_iter=10,tex=512)
