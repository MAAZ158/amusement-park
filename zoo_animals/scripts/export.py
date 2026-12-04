import bpy, sys
sys.path.insert(0, r"G:\roblox games\amusement park\zoo_animals\scripts")
import zookit as K
name = sys.argv[sys.argv.index('--') + 1]
bpy.ops.wm.open_mainfile(filepath=K.ROOT + '\\blend\\' + name + '.blend')
mesh = [o for o in bpy.data.objects if o.type == 'MESH'][0]
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
print('EXPORT', K.export_fbx(mesh, arm, name))
