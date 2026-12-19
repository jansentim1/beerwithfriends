"""Feasibility: one photoreal pils glass with Blender Cycles (bpy), CPU only.
usage: ~/.venvs/blender/bin/python tools/render/glass_test.py <out.png> [samples] [level]
"""
import bpy, bmesh, math, sys, time
out = sys.argv[1]; samples = int(sys.argv[2]) if len(sys.argv) > 2 else 64
level = float(sys.argv[3]) if len(sys.argv) > 3 else 0.8

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 480, 640
scene.render.film_transparent = True
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'

def lathe(name, profile, segments=96, close_top=False):
    """profile: list of (r, z) from bottom to top, revolved around z."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        ring = []
        for i in range(segments):
            a = 2 * math.pi * i / segments
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if a[i].co.xy.length < 1e-6 and a[j].co.xy.length < 1e-6:
                bm.faces.new((a[i], b[j], b[i]))
            elif b[i].co.xy.length < 1e-6 and b[j].co.xy.length < 1e-6:
                bm.faces.new((a[i], a[j], b[i]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.verts.ensure_lookup_table()
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    for p in mesh.polygons: p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh); bpy.context.collection.objects.link(obj)
    return obj

# Pils glass: tapered, 2 mm-ish wall, thick base. Units: height 1.0.
H = 1.0; rt, rb = 0.43, 0.30; wall = 0.018; base = 0.06
outer = [(0.0, 0.0), (rb * 0.9, 0.0), (rb, 0.02)] + [(rb + (rt - rb) * t, 0.02 + (H - 0.02) * t) for t in [i/12 for i in range(1, 13)]]
inner = [(rt - wall, H)] + [(rb - wall + (rt - rb) * t, base + (H - base) * t) for t in [i/12 for i in range(12, 0, -1)]] + [(rb - wall, base), (0.0, base)]
glass = lathe("Glass", outer + inner)
mat = bpy.data.materials.new("GlassMat"); mat.use_nodes = True
bsdf = mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
bsdf.inputs["Roughness"].default_value = 0.02
bsdf.inputs["IOR"].default_value = 1.5
bsdf.inputs["Transmission Weight"].default_value = 1.0
glass.data.materials.append(mat)

# Liquid: fills the cavity to `level`, slightly inset.
if level > 0.01:
    top = base + (H - base) * level
    eps = 0.002
    liq = [(0.0, base + eps), (rb - wall - eps, base + eps)] + \
          [(rb - wall - eps + (rt - rb) * ((z - base) / (H - base)), z) for z in [base + (top - base) * i / 10 for i in range(1, 11)]] + [(0.0, top)]
    liquid = lathe("Liquid", liq)
    lm = bpy.data.materials.new("Beer"); lm.use_nodes = True
    lb = lm.node_tree.nodes["Principled BSDF"]
    lb.inputs["Base Color"].default_value = (0.95, 0.55, 0.05, 1)
    lb.inputs["Roughness"].default_value = 0.05
    lb.inputs["IOR"].default_value = 1.34
    lb.inputs["Transmission Weight"].default_value = 1.0
    # Absorption colour via Volume Absorption for depth.
    vol = lm.node_tree.nodes.new("ShaderNodeVolumeAbsorption")
    vol.inputs["Color"].default_value = (0.95, 0.55, 0.08, 1); vol.inputs["Density"].default_value = 6.0
    lm.node_tree.links.new(vol.outputs["Volume"], lm.node_tree.nodes["Material Output"].inputs["Volume"])
    liquid.data.materials.append(lm)
    # Foam: a lumpy cap of spheres.
    import random; random.seed(3)
    fm = bpy.data.materials.new("Foam"); fm.use_nodes = True
    fb = fm.node_tree.nodes["Principled BSDF"]
    fb.inputs["Base Color"].default_value = (0.98, 0.96, 0.90, 1); fb.inputs["Roughness"].default_value = 0.9
    fb.inputs["Subsurface Weight"].default_value = 0.6
    rtop = rb - wall + (rt - rb) * ((top - base) / (H - base))
    for i in range(22):
        a = random.uniform(0, 2 * math.pi); rr = random.uniform(0, rtop * 0.85)
        s = random.uniform(0.05, 0.11)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=s, location=(rr * math.cos(a), rr * math.sin(a), top + s * 0.4), segments=24, ring_count=12)
        o = bpy.context.active_object; o.data.materials.append(fm)
        for p in o.data.polygons: p.use_smooth = True

# Ground: a shadow catcher.
bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
ground = bpy.context.active_object; ground.is_shadow_catcher = True

# Light: sky + a big soft key.
world = bpy.data.worlds.new("World"); scene.world = world; world.use_nodes = True
sky = world.node_tree.nodes.new("ShaderNodeTexSky"); sky.sky_type = 'MULTIPLE_SCATTERING'; sky.sun_elevation = math.radians(35); sky.sun_rotation = math.radians(220); sky.sun_intensity = 0.4
bg = world.node_tree.nodes["Background"]; bg.inputs["Strength"].default_value = 0.6
world.node_tree.links.new(sky.outputs["Color"], bg.inputs["Color"])
bpy.ops.object.light_add(type='AREA', location=(-1.6, -1.2, 1.8)); key = bpy.context.active_object
key.data.energy = 120; key.data.size = 1.6; key.rotation_euler = (math.radians(55), 0, math.radians(-50))
bpy.ops.object.light_add(type='AREA', location=(1.8, -0.6, 1.2)); fill = bpy.context.active_object
fill.data.energy = 40; fill.data.size = 2.0; fill.rotation_euler = (math.radians(65), 0, math.radians(70))

# Camera: slightly above, looking at the glass.
bpy.ops.object.camera_add(location=(0, -2.9, 0.75)); cam = bpy.context.active_object
cam.rotation_euler = (math.radians(80), 0, 0); cam.data.lens = 60; scene.camera = cam

scene.render.filepath = out
t = time.time(); bpy.ops.render.render(write_still=True)
print("rendered", out, "in", round(time.time() - t, 1), "s at", samples, "samples")
