"""ART2 3D pilot: studio scene — soft three-point light, shadow-catcher floor, 50 mm camera.

The film is transparent; `encode.py` composites every frame over the exact background colour,
so the background matches the hex value after encoding (MEDIA_SPEC §5) and the floor
contributes only its soft contact shadow.
"""

from __future__ import annotations

import math

import bpy
from mathutils import Vector

BACKGROUND = "#F4F0E8"  # MEDIA_SPEC §5 option 1 (cream); ART2-D02 settled by the coordinator (ART3)


def configure_device(kind: str = "cpu") -> str:
    """ART4: Cycles on the CPU (default) or the GPU. `gpu` tries OptiX, then CUDA, then HIP, Metal and
    oneAPI, enables every GPU of that backend and refuses to fall back silently to the CPU. Returns a
    description of the devices used (recorded in timing.json)."""
    scene = bpy.context.scene
    if kind == "cpu":
        scene.cycles.device = "CPU"
        import os

        return f"CPU ({os.cpu_count()} threads)"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            prefs.compute_device_type = backend
        except TypeError:
            continue
        prefs.refresh_devices()
        gpus = [d for d in prefs.devices if d.type == backend]
        if not gpus:
            continue
        for d in prefs.devices:
            d.use = d.type == backend
        scene.cycles.device = "GPU"
        return f"{backend}: " + ", ".join(d.name for d in gpus)
    raise SystemExit("--device gpu: no OptiX, CUDA, HIP, Metal or oneAPI device found (check the NVIDIA driver); "
                     "nothing was rendered")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.render.film_transparent = True
    scene.render.resolution_x = 720
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.fps = 30
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.use_persistent_data = True
    return scene


def world(strength=0.35):
    w = bpy.data.worlds.new("studio")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.9, 0.9, 0.92, 1)
    bg.inputs["Strength"].default_value = strength
    bpy.context.scene.world = w


def area_light(name, location, target, energy, size, colour=(1, 1, 1), shadow=True):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.use_shadow = shadow
    data.size = size
    data.shape = "DISK"
    data.color = colour
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    direction = Vector(target) - Vector(location)
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    return obj


# ART4 look: a brighter, smaller key and a weaker fill raise the key-to-fill ratio (crisper form);
# a stronger rim sharpens the silhouette. Placement is ART2's, so the contact shadow keeps its shape.
KEY_ENERGY, KEY_SIZE = 380, 2.4
FILL_ENERGY = 55
RIM_ENERGY = 320


def lights(subject=(0, 0, 0.9), scale=1.0):
    """Soft key 45° front-right and high (short soft floor shadow), shadowless fill and rim."""
    s = Vector(subject)
    area_light("key", s + Vector((-1.7, -1.7, 3.9)) * scale, s, KEY_ENERGY * scale ** 2, KEY_SIZE * scale,
               (1.0, 0.98, 0.95))
    area_light("fill", s + Vector((2.8, -2.2, 1.0)) * scale, s, FILL_ENERGY * scale ** 2, 3.0 * scale,
               (0.95, 0.97, 1.0), shadow=False)
    area_light("rim", s + Vector((-0.6, 3.2, 2.6)) * scale, s, RIM_ENERGY * scale ** 2, 1.6 * scale, shadow=False)


def floor():
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
    plane = bpy.context.active_object
    plane.name = "floor_shadow"
    plane.is_shadow_catcher = True
    return plane


MAT = "#8A6A43"  # ART4: base colour; renders as a warm sand about RGB 236, 189, 138 under the key (ART3 #CDB590
# rendered almost white, 255, 255, 215). Still a plain sand mat (MEDIA_SPEC §4).


def mat_object(length=1.9, width=0.66, thickness=0.006, centre=(0, 0), colour=None):
    """A plain sand exercise mat (MEDIA_SPEC §4) for floor exercises."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(centre[0], centre[1], thickness / 2))
    mat_obj = bpy.context.active_object
    mat_obj.name = "exercise_mat"
    mat_obj.scale = (width, length, thickness)
    bev = mat_obj.modifiers.new("Bevel", "BEVEL")
    bev.width = 0.003
    bev.segments = 2
    m = bpy.data.materials.new("mat_sand")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    colour = colour or MAT
    rgb = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    bsdf.inputs["Base Color"].default_value = (*[c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
                                                 for c in rgb], 1)
    bsdf.inputs["Roughness"].default_value = 0.9
    mat_obj.data.materials.append(m)
    return mat_obj


def camera(location, target, lens=50.0):
    data = bpy.data.cameras.new("camera")
    data.lens = lens
    data.sensor_width = 36
    data.sensor_fit = "HORIZONTAL"
    cam = bpy.data.objects.new("camera", data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = location
    direction = Vector(target) - Vector(location)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def frame_camera(bounds_min, bounds_max, view_dir, fill=0.80, lens=50.0, height=None):
    """Places a camera looking along view_dir so the bounds fill `fill` of the frame (8 % margin)."""
    bmin, bmax = Vector(bounds_min), Vector(bounds_max)
    centre = (bmin + bmax) / 2
    view = Vector(view_dir).normalized()
    up = Vector((0, 0, 1))
    right = view.cross(up).normalized()
    up2 = right.cross(view).normalized()
    corners = [Vector((x, y, z)) for x in (bmin.x, bmax.x) for y in (bmin.y, bmax.y) for z in (bmin.z, bmax.z)]
    half = max(max(abs((c - centre).dot(right)) for c in corners), max(abs((c - centre).dot(up2)) for c in corners))
    half_fov = math.atan(18.0 / lens)
    depth = max(abs((c - centre).dot(view)) for c in corners)
    distance = half / fill / math.tan(half_fov) + depth
    eye = centre - view * distance
    if height is not None:
        eye.z = height
    return camera(eye, centre, lens)
