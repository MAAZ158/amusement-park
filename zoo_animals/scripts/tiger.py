import sys, importlib
sys.path.insert(0, r"G:\roblox games\amusement park\zoo_animals\scripts")
import zookit as K; importlib.reload(K)
from zookit import *

K.reset()
M = lambda pts: K.mirror_pts(pts)

# ---------------- body (fused organic mass)
parts = []
parts.append(tube('torso', [(0,-0.55,0.92),(0,-0.2,0.98),(0,0.25,0.95),(0,0.65,0.9),(0,0.95,0.84)],
                  [(0.36,0.42),(0.40,0.46),(0.38,0.44),(0.36,0.42),(0.30,0.34)]))
parts.append(tube('neck', [(0,-0.5,1.0),(0,-0.78,1.08),(0,-0.92,1.1)], [(0.34,0.36),(0.32,0.34),(0.30,0.30)]))
parts.append(blob('head', (0,-1.05,1.08), (0.33,0.30,0.28)))
parts.append(blob('muzzle', (0,-1.36,1.0), (0.19,0.20,0.13)))
parts.append(blob('chin', (0,-1.33,0.92), (0.14,0.16,0.07)))
for s in (1, -1):
    parts.append(blob('cheek', (0.26*s,-1.12,0.98), (0.15,0.15,0.15)))
    parts.append(blob('brow', (0.13*s,-1.28,1.16), (0.09,0.09,0.05)))
    parts.append(tube('fl', [(0.28*s,-0.4,0.85),(0.29*s,-0.45,0.45),(0.27*s,-0.5,0.14)], [0.22,0.17,0.12]))
    parts.append(blob('fpaw', (0.27*s,-0.6,0.075), (0.14,0.2,0.08)))
    parts.append(blob('shoulder', (0.27*s,-0.4,0.9), (0.2,0.28,0.3)))
    parts.append(tube('bl', [(0.28*s,0.75,0.82),(0.3*s,0.6,0.5),(0.27*s,0.88,0.32),(0.26*s,0.84,0.1)], [0.24,0.17,0.11,0.10]))
    parts.append(blob('thigh', (0.3*s,0.75,0.72), (0.21,0.3,0.31)))
    parts.append(blob('bpaw', (0.26*s,0.76,0.075), (0.14,0.21,0.08)))
parts.append(tube('tail', [(0,0.95,0.84),(0,1.35,0.76),(0,1.75,0.66),(0,2.1,0.68),(0,2.35,0.82)],
                  [0.125,0.115,0.105,0.1,0.08]))
body = K.fuse(parts, 'Tiger', voxel=0.035, smooth_iter=14, target_tris=5500)
K.set_region(body, 0)

det = []
def add(o, region, bone=None):
    K.set_region(o, region); det.append(o)
for s in (1, -1):
    add(K.blob('eye', (0.15*s,-1.31,1.12), (0.055,0.045,0.05), seg=14, rings=10), 1)
    add(K.blob('pupil', (0.15*s,-1.345,1.122), (0.026,0.016,0.038), seg=10, rings=8), 2)
    add(K.blob('ear', (0.23*s,-1.0,1.34), (0.115,0.05,0.125), rot=(0,0,-18*s), seg=14, rings=10), 8)
    add(K.blob('earin', (0.23*s,-1.035,1.34), (0.07,0.025,0.085), rot=(0,0,-18*s), seg=12, rings=8), 4)
    for k in range(3):
        add(K.blob('claw', (0.27*s+(k-1)*0.055*s,-0.8,0.05), (0.014,0.04,0.014), seg=8, rings=6), 5)
    add(K.blob('fang', (0.07*s,-1.53,0.94), (0.014,0.014,0.04), seg=8, rings=6), 5)
    for k in range(3):
        add(K.tube('whisk', [(0.1*s,-1.5,1.0-k*0.02),(0.26*s,-1.55,1.0+(k-1)*0.04-k*0.02),(0.4*s,-1.57,1.0+(k-1)*0.07-k*0.02)], [0.005,0.004,0.002], sides=4), 9)
add(K.blob('nose', (0,-1.555,1.05), (0.065,0.04,0.045), seg=12, rings=8), 3)
add(K.tube('mouth', [(-0.14,-1.49,0.96),(-0.06,-1.55,0.96),(0.06,-1.55,0.96),(0.14,-1.49,0.96)], [0.009]*4, sides=6), 6)

tiger = K.join([body] + det, 'Tiger')
K.shade_smooth(tiger)
K.unwrap(tiger)

# ---------------- texture
ORANGE = hexc('#df6a14'); CREAM = hexc('#f6ead2'); DARK = hexc('#1a110c'); DEEP = hexc('#bf4f0e')
def tiger_color(P, N):
    x, y, z = P[:,0], P[:,1], P[:,2]
    n = vnoise(P * np.array([4.0, 3.0, 4.0])); n2 = vnoise(P * 18)
    col = np.tile(ORANGE, (len(P), 1))
    col = lerp(col, DEEP, smooth(0.45, 0.8, n) * 0.5 * smooth(0.45, 1.0, z))
    ax = np.abs(x)
    under = smooth(-0.15, -0.7, N[:,2]) * smooth(0.95, 0.6, z) * (y > -0.65)
    muzzle = smooth(-1.28, -1.36, y) * smooth(1.08, 0.98, z)
    chin = smooth(-1.18, -1.26, y) * smooth(0.98, 0.9, z)
    cheek = smooth(0.2, 0.27, ax) * smooth(-1.0, -1.08, y) * smooth(-1.3, -1.22, y) * smooth(1.02, 0.94, z)
    chest = smooth(-0.5, -0.62, y) * smooth(0.95, 0.65, z) * smooth(-0.1, -0.5, N[:,2])
    legin = smooth(0.35, 0.2, ax) * smooth(0.55, 0.3, z)
    tailu = smooth(1.15, 1.5, y) * smooth(-0.1, -0.5, N[:,2])
    white = np.clip(under + muzzle + chin + cheek + chest + legin * 0.9 + tailu * 0.9, 0, 1)
    col = lerp(col, CREAM, white)
    f = np.sin(y * 16 + (n - 0.5) * 6.0 + z * 4.0)
    s_body = smooth(0.58, 0.74, f) * smooth(0.55, 0.8, z) * (y > -0.78) * (y < 1.1) * smooth(0.55, 0.15, white)
    fl = np.sin(z * 30 + (n - 0.5) * 3.5 + np.abs(y) * 3)
    s_leg = smooth(0.5, 0.7, fl) * smooth(0.6, 0.4, z) * smooth(0.5, 0.1, white) * (np.abs(N[:,0]) > 0.2)
    fh = np.sin(x * 60 + (n2 - 0.5) * 2)
    s_head = smooth(0.55, 0.72, fh) * smooth(0.25, 0.5, N[:,2]) * (y < -0.95) * (y > -1.32) * smooth(1.05, 1.15, z)
    fc = np.sin(z * 60 + (n2 - 0.5) * 2)
    s_cheek = smooth(0.6, 0.75, fc) * smooth(0.2, 0.28, ax) * (y < -1.0) * (y > -1.3) * (z < 1.12) * smooth(0.7, 0.3, white)
    ft = np.sin(y * 15)
    s_tail = smooth(0.0, 0.25, ft) * smooth(1.1, 1.3, y)
    s_tip = smooth(2.25, 2.3, y)
    bridge = smooth(0.035, 0.0, ax) * (y < -1.2) * (y > -1.5) * smooth(1.02, 1.08, z) * 0.6
    st = np.clip(s_body + s_leg + s_head + s_cheek + s_tail + s_tip + bridge, 0, 1)
    col = lerp(col, DARK, st)
    col = col * (0.94 + 0.12 * n2)[:, None]
    return col
REG = {1: '#f2b630', 2: '#0b0706', 3: '#d9788a', 4: '#e9a0a0', 5: '#f4efe2', 6: '#2a1410', 8: '#1a110c', 9: '#f4efe2'}
K.bake_texture(tiger, tiger_color, REG, size=1024, name='Tiger_tex')

# ---------------- rig
bones = [
 ('Hips',(0,0.85,0.86),(0,0.5,0.9),None),
 ('Spine',(0,0.5,0.9),(0,-0.45,1.0),'Hips'),
 ('Neck',(0,-0.5,1.0),(0,-0.92,1.1),'Spine'),
 ('Head',(0,-0.92,1.1),(0,-1.55,1.02),'Neck'),
 ('Tail1',(0,0.95,0.84),(0,1.35,0.76),'Hips'),
 ('Tail2',(0,1.35,0.76),(0,1.75,0.66),'Tail1'),
 ('Tail3',(0,1.75,0.66),(0,2.1,0.68),'Tail2'),
 ('Tail4',(0,2.1,0.68),(0,2.38,0.84),'Tail3'),
]
for s, S in ((1,'L'),(-1,'R')):
    bones += [
     ('F'+S+'_Upper',(0.28*s,-0.4,0.85),(0.29*s,-0.45,0.45),'Spine'),
     ('F'+S+'_Lower',(0.29*s,-0.45,0.45),(0.27*s,-0.5,0.14),'F'+S+'_Upper'),
     ('F'+S+'_Paw',(0.27*s,-0.5,0.14),(0.27*s,-0.72,0.04),'F'+S+'_Lower'),
     ('B'+S+'_Thigh',(0.28*s,0.75,0.82),(0.3*s,0.6,0.5),'Hips'),
     ('B'+S+'_Shin',(0.3*s,0.6,0.5),(0.26*s,0.86,0.12),'B'+S+'_Thigh'),
     ('B'+S+'_Paw',(0.26*s,0.86,0.12),(0.26*s,0.72,0.04),'B'+S+'_Shin'),
    ]
ov = {1:'Head',2:'Head',3:'Head',4:'Head',6:'Head',8:'Head',9:'Head'}
arm = K.rig(tiger, bones, 'Tiger', overrides=ov, power=4.0)
# claws + fang (region 5): weight by nearest bone, leave default
K.save_blend('tiger')
print('tris', len(tiger.data.loop_triangles) if tiger.data.loop_triangles else sum(len(p.vertices)-2 for p in tiger.data.polygons), 'verts', len(tiger.data.vertices))
