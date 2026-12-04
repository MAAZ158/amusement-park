import sys
sys.path.insert(0, r"G:\roblox games\amusement park\zoo_animals\scripts")
import zookit as K
from zookit import *
SCALE = 0.028   # studs per blender-metre /100 : 1 m ~ 2.8 studs (avatar-consistent)

def eye_set(s, c, r, iris=1, hl=True):
    """eye on side s (+1/-1). c=(x,y,z) for +x eye, r radii."""
    out = [(K.blob('eye', (c[0]*s, c[1], c[2]), r, seg=10, rings=6), iris),
           (K.blob('pupil', (c[0]*s, c[1]-r[1]*0.55, c[2]), (r[0]*0.62, r[1]*0.5, r[2]*0.7), seg=8, rings=5), 2)]
    if hl:
        out.append((K.blob('hl', (c[0]*s + r[0]*0.2*s, c[1]-r[1]*0.9, c[2]+r[2]*0.45), (r[0]*0.2, r[1]*0.15, r[2]*0.2), seg=6, rings=4), 15))
    return out

def whiskers(s, root, n=3, length=0.3, spread=0.06, drop=0.02, th=0.004, region=9):
    out = []
    for k in range(n):
        x, y, z = root
        out.append((K.tube('whisk', [(x*s, y, z - k*drop), ((x+length*0.5)*s, y-0.05, z + (k-(n-1)/2)*spread*0.6 - k*drop), ((x+length)*s, y-0.07, z + (k-(n-1)/2)*spread - k*drop)],
                           [th, th*0.75, th*0.4], sides=4), region))
    return out

BASE_REG = {2: '#0b0706', 15: '#ffffff', 9: '#f1ede2'}
