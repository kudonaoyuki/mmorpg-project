import bpy
import math
import os
from mathutils import Vector

MODELS_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "game", "assets", "models"))
OUT_DIR = r"C:\Users\user\.gemini\antigravity\brain\89c21ed8-4703-4450-a4f3-fef75c472241"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def configure_render(world_rgb=(0.55, 0.72, 0.90), world_strength=0.42):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    try:
        scene.cycles.use_denoising = True
    except Exception:
        pass
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transmission_bounces = 4
    scene.cycles.transparent_max_bounces = 4

    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = -0.55

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (world_rgb[0], world_rgb[1], world_rgb[2], 1.0)
        bg.inputs["Strength"].default_value = world_strength

    # メイン太陽光
    sun_data = bpy.data.lights.new("KeySun", type="SUN")
    sun_data.energy = 2.4
    sun_data.color = (1.0, 0.95, 0.86)
    sun_obj = bpy.data.objects.new("KeySun", sun_data)
    sun_obj.rotation_euler = (math.radians(48), math.radians(15), math.radians(-35))
    bpy.context.collection.objects.link(sun_obj)

    # 反対側からの柔らかい補助光
    fill_data = bpy.data.lights.new("FillSun", type="SUN")
    fill_data.energy = 0.45
    fill_data.color = (0.78, 0.88, 1.0)
    fill_obj = bpy.data.objects.new("FillSun", fill_data)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-15), math.radians(145))
    bpy.context.collection.objects.link(fill_obj)


def setup_camera(loc, target, lens=40.0):
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = lens
    cam_data.clip_end = 500.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    cam_obj.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj


def make_floor(size=40.0, rgba=(0.88, 0.90, 0.94, 1.0), z=0.0, shape="plane"):
    mat = bpy.data.materials.new("FloorMat")
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.88
    if shape == "cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=size, depth=0.14, location=(0, 0, z))
    else:
        bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    fl = bpy.context.active_object
    fl.data.materials.append(mat)
    return fl


def place_glb(filename, loc=(0, 0, 0), rot_deg=(0, 0, 0), scale=1.0):
    path = os.path.join(MODELS_DIR, filename)
    if not os.path.exists(path):
        print(f"[Missing] {path}")
        return None
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.import_scene.gltf(filepath=path)
    top_objs = [obj for obj in bpy.context.selected_objects if obj.parent is None]
    root = bpy.data.objects.new(f"Root_{filename}", None)
    bpy.context.collection.objects.link(root)
    for obj in top_objs:
        obj.parent = root
    root.location = Vector(loc)
    root.rotation_euler = (math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2]))
    root.scale = (scale, scale, scale)
    return root


def render_to(filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"[Rendered] {path}")


# ==============================================================================
# 1. ソラリスの街 3D風景 (preview_solaris_town.png)
# Godotの(X, Y, Z) -> Blenderの(X, -Z, Y) に対応
# ==============================================================================
def render_solaris_town():
    clear_scene()
    configure_render(world_rgb=(0.45, 0.72, 0.96), world_strength=0.45)

    # 草原＆石畳広場
    make_floor(size=80.0, rgba=(0.24, 0.56, 0.22, 1.0), z=0.0)
    make_floor(size=8.6, rgba=(0.74, 0.68, 0.58, 1.0), z=0.05, shape="cylinder")

    # 釣り池（手前側: Blender Y = -14.5）
    mat_rim = bpy.data.materials.new("PondRim")
    mat_rim.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.62, 0.58, 0.50, 1.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=4.8, depth=0.14, location=(0, -14.5, 0.05))
    bpy.context.active_object.data.materials.append(mat_rim)
    mat_water = bpy.data.materials.new("PondWater")
    mat_water.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.62, 0.90, 1.0)
    mat_water.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.12
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=4.3, depth=0.16, location=(0, -14.5, 0.08))
    bpy.context.active_object.data.materials.append(mat_water)

    # 中央2段噴水 & 北側の星降る大樹
    place_glb("env_fountain.glb", (0, 0, 0), (0, 0, 0), 1.0)
    place_glb("env_astral_tree.glb", (0, 5.0, 0), (0, 0, 0), 1.15)

    # 左右の露店屋台
    place_glb("env_stall.glb", (-5.0, 2.5, 0), (0, 0, -135), 1.0)
    place_glb("env_stall.glb", (5.0, 2.5, 0), (0, 0, 135), 1.0)

    # 西側（西洋街区・風車・広葉樹）
    place_glb("env_house_west.glb", (-13.5, 9.0, 0), (0, 0, 145), 1.0)
    place_glb("env_house_blue.glb", (-9.5, -8.8, 0), (0, 0, -150), 1.0)
    place_glb("env_windmill.glb", (-16.5, 3.5, 0), (0, 0, -110), 1.05)
    place_glb("env_tree_oak.glb", (-11.0, 2.0, 0), (0, 0, 20), 1.05)
    place_glb("env_tree_oak.glb", (-13.8, -3.2, 0), (0, 0, 110), 1.0)

    # 東側（太鼓橋・明神鳥居・東方の社・桜並木）
    place_glb("env_bridge.glb", (8.8, 5.0, 0), (0, 0, 25), 0.95)
    place_glb("env_torii.glb", (11.6, 8.5, 0), (0, 0, -145), 1.0)
    place_glb("env_shrine.glb", (14.2, 13.0, 0), (0, 0, -145), 1.05)
    place_glb("env_tree_sakura.glb", (15.8, 7.6, 0), (0, 0, 15), 1.05)
    place_glb("env_tree_sakura.glb", (9.2, 10.6, 0), (0, 0, -30), 0.95)
    place_glb("env_tree_sakura.glb", (11.8, 15.2, 0), (0, 0, 45), 1.0)

    # 手前の小舟×2
    place_glb("env_boat.glb", (2.15, -13.8, 0.06), (0, 0, 28), 0.95)
    place_glb("env_boat.glb", (-2.35, -15.2, 0.06), (0, 0, -38), 0.88)

    setup_camera(loc=(0.0, -35.5, 22.5), target=(0.0, -1.2, 1.8), lens=29.0)
    render_to("preview_solaris_town.png")


# ==============================================================================
# 2. 全武器・盾・鞘 17種ギャラリー (preview_weapons.png)
# ==============================================================================
def render_weapons():
    clear_scene()
    configure_render(world_rgb=(0.72, 0.78, 0.86), world_strength=0.42)
    make_floor(size=44.0, rgba=(0.56, 0.60, 0.68, 1.0), z=-0.02)

    row1 = [
        ("weapon_sword.glb", (-6.0, 1.2, 0.95), (0, 0, 0), 1.05),
        ("weapon_flame_blade.glb", (-4.5, 1.2, 0.95), (0, 0, 0), 0.95),
        ("shield_star.glb", (-3.0, 1.2, 1.15), (0, 0, 180), 1.25),
        ("weapon_katana.glb", (-1.5, 1.2, 0.95), (0, 0, 0), 1.05),
        ("prop_saya.glb", (-0.2, 1.2, 1.25), (0, 0, 0), 1.15),
        ("weapon_staff.glb", (1.2, 1.2, 1.05), (0, 0, 0), 1.0),
        ("weapon_scepter.glb", (2.7, 1.2, 1.05), (0, 0, 0), 1.0),
        ("weapon_bow.glb", (4.3, 1.2, 1.25), (0, 0, 90), 1.05),
        ("weapon_dagger.glb", (5.8, 1.2, 1.0), (0, 0, 0), 1.35),
    ]
    row2 = [
        ("weapon_grimoire.glb", (-5.4, -2.6, 0.55), (28, 0, 180), 1.4),
        ("weapon_hammer.glb", (-3.8, -2.6, 0.48), (0, 0, 90), 1.15),
        ("weapon_flask.glb", (-2.2, -2.6, 0.48), (0, 0, 0), 1.65),
        ("weapon_fan.glb", (-0.6, -2.6, 0.50), (0, 0, 180), 1.5),
        ("weapon_rifle.glb", (1.0, -2.6, 0.55), (0, 0, -90), 1.35),
        ("weapon_pan.glb", (2.7, -2.6, 0.58), (-58, 0, 180), 1.35),
        ("weapon_rod.glb", (4.2, -2.6, 0.48), (0, 0, -90), 0.98),
        ("weapon_pickaxe.glb", (5.7, -2.6, 0.48), (0, 0, 90), 1.15),
    ]
    for fn, loc, rot, sc in row1 + row2:
        place_glb(fn, loc, rot, sc)

    setup_camera(loc=(0.0, -14.8, 5.4), target=(0.0, -0.8, 1.05), lens=34.0)
    render_to("preview_weapons.png")


# ==============================================================================
# 3. 全頭装備・帽子 8種ギャラリー (preview_hats.png)
# ==============================================================================
def render_hats():
    clear_scene()
    configure_render(world_rgb=(0.74, 0.80, 0.88), world_strength=0.42)
    make_floor(size=32.0, rgba=(0.58, 0.62, 0.70, 1.0), z=0.0)

    hats_r1 = [
        ("hat_wizard.glb", (-3.1, 1.1, 0.16), (0, 0, 160), 1.38),
        ("hat_ranger.glb", (-1.05, 1.1, 0.16), (0, 0, 160), 1.38),
        ("hat_paladin_helm.glb", (1.05, 1.1, 0.36), (0, 0, 160), 1.38),
        ("hat_circlet.glb", (3.1, 1.1, 0.30), (0, 0, 180), 1.55),
    ]
    hats_r2 = [
        ("hat_eboshi.glb", (-3.1, -1.5, 0.12), (0, 0, 155), 1.38),
        ("hat_goggles.glb", (-1.05, -1.5, 0.22), (0, 0, 165), 1.48),
        ("hat_chef.glb", (1.05, -1.5, 0.12), (0, 0, 180), 1.38),
        ("hat_straw.glb", (3.1, -1.5, 0.16), (0, 0, 180), 1.38),
    ]
    for fn, loc, rot, sc in hats_r1 + hats_r2:
        place_glb(fn, loc, rot, sc)

    setup_camera(loc=(0.0, -10.4, 4.3), target=(0.0, -0.2, 0.50), lens=37.0)
    render_to("preview_hats.png")


# ==============================================================================
# 4. 敵モンスター＆レイドボス 4種ギャラリー (preview_enemies.png)
# ==============================================================================
def render_enemies():
    clear_scene()
    configure_render(world_rgb=(0.60, 0.74, 0.88), world_strength=0.42)
    make_floor(size=28.0, rgba=(0.30, 0.54, 0.26, 1.0), z=0.0)

    place_glb("enemy_slime_green.glb", (-3.1, -0.4, 0.0), (0, 0, 165), 1.15)
    place_glb("enemy_slime_blue.glb", (-1.75, -0.4, 0.0), (0, 0, 175), 1.15)
    place_glb("enemy_mushroom.glb", (-0.15, -0.2, 0.0), (0, 0, 170), 1.25)
    place_glb("boss_golem.glb", (2.35, 0.5, 0.0), (0, 0, 195), 1.08)

    setup_camera(loc=(0.0, -8.8, 3.2), target=(0.15, 0.0, 1.15), lens=38.0)
    render_to("preview_enemies.png")


if __name__ == "__main__":
    render_solaris_town()
    render_weapons()
    render_hats()
    render_enemies()
    print("=== ALL 4 PREVIEW GALLERY PNGS RENDERED ===")
