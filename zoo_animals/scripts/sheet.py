import bpy, sys, numpy as np
a = sys.argv[sys.argv.index('--') + 1:]
out, view, cols = a[0], a[1], int(a[2]); names = a[3:]
D = r"G:\roblox games\amusement park\zoo_animals\shots"
ims = []
for n in names:
    im = bpy.data.images.load(f"{D}\{n}_{view}.png"); w, h = im.size
    arr = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    ims.append(arr[60:540, 150:750])  # rows from bottom: crop symmetric-ish
rows = (len(ims) + cols - 1) // cols; ch, cw = ims[0].shape[:2]
S = np.ones((rows * ch, cols * cw, 4), np.float32)
for i, arr in enumerate(ims):
    r, c = divmod(i, cols); rr = rows - 1 - r
    S[rr * ch:(rr + 1) * ch, c * cw:(c + 1) * cw] = arr
o = bpy.data.images.new('s', cols * cw, rows * ch); o.pixels.foreach_set(S.ravel()); o.filepath_raw = f"{D}\{out}"; o.file_format = 'PNG'; o.save()
print('SHEET', out)
