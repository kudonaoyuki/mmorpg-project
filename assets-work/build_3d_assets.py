import bpy
import bmesh
import math
import os

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "game", "assets", "models"))
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, roughness=0.55, metallic=0.0, emission=None, emission_strength=1.5):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if rgba[3] < 0.999:
            if "Alpha" in bsdf.inputs:
                bsdf.inputs["Alpha"].default_value = rgba[3]
            if hasattr(mat, "surface_render_method"):
                mat.surface_render_method = "BLENDED"
            elif hasattr(mat, "blend_method"):
                mat.blend_method = "BLEND"
        if emission is not None:
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = (emission[0], emission[1], emission[2], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def assign_mat(obj, mat, smooth=True):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = smooth


def export_glb(filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )
    print(f"[Exported] {path}")


# ==============================================================================
# 1. 剣士の片手剣 (weapon_sword.glb) — 原点=グリップ握り位置、+Z(Godot +Y)へ刀身が伸びる
# ==============================================================================
def build_sword():
    clear_scene()
    m_silver = make_mat("BladeSilver", (0.83, 0.87, 0.93, 1.0), roughness=0.22, metallic=0.85)
    m_gold = make_mat("GuardGold", (0.94, 0.74, 0.24, 1.0), roughness=0.28, metallic=0.80)
    m_red = make_mat("GripRed", (0.68, 0.16, 0.16, 1.0), roughness=0.75)

    # グリップ
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.042, depth=0.28, location=(0, 0, 0.0))
    assign_mat(bpy.context.active_object, m_red)

    # ポメル（柄頭）
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.065, location=(0, 0, -0.16))
    assign_mat(bpy.context.active_object, m_gold)

    # クロスガード（金色の鍔＋中央ダイヤ）
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.16))
    guard = bpy.context.active_object
    guard.scale = (0.22, 0.055, 0.045)
    assign_mat(guard, m_gold, smooth=False)

    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.085, location=(0, 0, 0.18))
    gem = bpy.context.active_object
    gem.scale = (1.0, 0.55, 1.25)
    assign_mat(gem, m_gold, smooth=False)

    # 刀身（ひし形断面＋切っ先テーパー）
    mesh = bpy.data.meshes.new("SwordBlade")
    bm = bmesh.new()
    v_b1 = bm.verts.new((-0.085, 0.0, 0.18))
    v_b2 = bm.verts.new((0.0, -0.028, 0.18))
    v_b3 = bm.verts.new((0.085, 0.0, 0.18))
    v_b4 = bm.verts.new((0.0, 0.028, 0.18))

    v_m1 = bm.verts.new((-0.072, 0.0, 0.88))
    v_m2 = bm.verts.new((0.0, -0.022, 0.88))
    v_m3 = bm.verts.new((0.072, 0.0, 0.88))
    v_m4 = bm.verts.new((0.0, 0.022, 0.88))

    v_tip = bm.verts.new((0.0, 0.0, 1.12))

    bm.faces.new((v_b1, v_b2, v_m2, v_m1))
    bm.faces.new((v_b2, v_b3, v_m3, v_m2))
    bm.faces.new((v_b3, v_b4, v_m4, v_m3))
    bm.faces.new((v_b4, v_b1, v_m1, v_m4))
    bm.faces.new((v_m1, v_m2, v_tip))
    bm.faces.new((v_m2, v_m3, v_tip))
    bm.faces.new((v_m3, v_m4, v_tip))
    bm.faces.new((v_m4, v_m1, v_tip))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    blade_obj = bpy.data.objects.new("Blade", mesh)
    bpy.context.collection.objects.link(blade_obj)
    assign_mat(blade_obj, m_silver, smooth=False)

    export_glb("weapon_sword.glb")


# ==============================================================================
# 2. 星の紋章のカイトシールド (shield_star.glb) — +Y側(Godot -Z正面)が表側
# ==============================================================================
def build_shield():
    clear_scene()
    m_rim = make_mat("ShieldRim", (0.72, 0.75, 0.80, 1.0), roughness=0.32, metallic=0.80)
    m_face = make_mat("ShieldWood", (0.48, 0.34, 0.22, 1.0), roughness=0.70)
    m_gold = make_mat("StarGold", (0.98, 0.80, 0.26, 1.0), roughness=0.25, metallic=0.85, emission=(0.35, 0.25, 0.05), emission_strength=0.4)
    m_strap = make_mat("StrapLeather", (0.32, 0.18, 0.10, 1.0), roughness=0.85)

    # カイトシールド輪郭（5角形ベース）
    pts = [
        (-0.28, 0.32),
        (0.28, 0.32),
        (0.30, -0.02),
        (0.0, -0.40),
        (-0.30, -0.02),
    ]

    # 外枠リム
    mesh_rim = bpy.data.meshes.new("ShieldRimMesh")
    bm = bmesh.new()
    front_v = [bm.verts.new((x, 0.045, z)) for x, z in pts]
    back_v = [bm.verts.new((x * 0.96, -0.035, z * 0.96)) for x, z in pts]
    bm.faces.new(front_v)
    bm.faces.new(list(reversed(back_v)))
    n = len(pts)
    for i in range(n):
        bm.faces.new((front_v[i], back_v[i], back_v[(i + 1) % n], front_v[(i + 1) % n]))
    bm.normal_update()
    bm.to_mesh(mesh_rim)
    bm.free()
    obj_rim = bpy.data.objects.new("ShieldBase", mesh_rim)
    bpy.context.collection.objects.link(obj_rim)
    assign_mat(obj_rim, m_rim, smooth=False)

    # 内側パネル
    mesh_in = bpy.data.meshes.new("ShieldInnerMesh")
    bm2 = bmesh.new()
    in_f = [bm2.verts.new((x * 0.80, 0.058, z * 0.80)) for x, z in pts]
    in_b = [bm2.verts.new((x * 0.84, 0.040, z * 0.84)) for x, z in pts]
    bm2.faces.new(in_f)
    for i in range(n):
        bm2.faces.new((in_f[i], in_b[i], in_b[(i + 1) % n], in_f[(i + 1) % n]))
    bm2.normal_update()
    bm2.to_mesh(mesh_in)
    bm2.free()
    obj_in = bpy.data.objects.new("ShieldInner", mesh_in)
    bpy.context.collection.objects.link(obj_in)
    assign_mat(obj_in, m_face, smooth=False)

    # 八芒星エンブレム（表側 +Y）
    for idx, length in enumerate([0.22, 0.14]):
        rot_offset = 0.0 if idx == 0 else math.pi / 4.0
        for k in range(2):
            ang = rot_offset + k * (math.pi / 2.0)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.072, -0.02))
            ray = bpy.context.active_object
            ray.scale = (0.042, 0.022, length)
            ray.rotation_euler = (0.0, ang, 0.0)
            assign_mat(ray, m_gold, smooth=False)

    # 裏側の革取っ手
    for sx in [-0.10, 0.10]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, -0.055, 0.02))
        st = bpy.context.active_object
        st.scale = (0.025, 0.03, 0.14)
        assign_mat(st, m_strap, smooth=False)

    export_glb("shield_star.glb")


# ==============================================================================
# 3. 侍の打刀 (weapon_katana.glb) ＆ 黒い鞘 (prop_saya.glb)
# ==============================================================================
def build_katana_and_saya():
    # --- 打刀 ---
    clear_scene()
    m_blade = make_mat("KatanaSteel", (0.88, 0.91, 0.96, 1.0), roughness=0.16, metallic=0.92)
    m_tsuka = make_mat("KatanaGrip", (0.15, 0.15, 0.18, 1.0), roughness=0.75)
    m_gold = make_mat("KatanaGold", (0.88, 0.72, 0.25, 1.0), roughness=0.3, metallic=0.8)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.034, depth=0.30, location=(0, 0, 0.0))
    assign_mat(bpy.context.active_object, m_tsuka)

    # 丸鍔
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.095, depth=0.025, location=(0, 0, 0.16))
    assign_mat(bpy.context.active_object, m_tsuka)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.040, depth=0.04, location=(0, 0, 0.19))
    assign_mat(bpy.context.active_object, m_gold)

    # 反りのある日本刀ブレード
    mesh = bpy.data.meshes.new("KatanaBlade")
    bm = bmesh.new()
    segs = 8
    rings = []
    for i in range(segs + 1):
        t = i / segs
        z = 0.20 + t * 0.98
        curve_y = -(t * t) * 0.09  # わずかな美しい反り
        w = 0.036 * (1.0 - t * 0.35)
        v1 = bm.verts.new((0.0, curve_y + w, z))      # 刃側
        v2 = bm.verts.new((-0.016, curve_y - w * 0.4, z))
        v3 = bm.verts.new((0.0, curve_y - w, z))      # 峰側
        v4 = bm.verts.new((0.016, curve_y - w * 0.4, z))
        rings.append((v1, v2, v3, v4))
    for i in range(segs):
        a = rings[i]
        b = rings[i + 1]
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    tip = bm.verts.new((0.0, -0.10, 1.24))
    last = rings[-1]
    for k in range(4):
        bm.faces.new((last[k], last[(k + 1) % 4], tip))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    b_obj = bpy.data.objects.new("KatanaBladeObj", mesh)
    bpy.context.collection.objects.link(b_obj)
    assign_mat(b_obj, m_blade, smooth=False)
    export_glb("weapon_katana.glb")

    # --- 黒い鞘 (prop_saya.glb) ---
    clear_scene()
    m_black = make_mat("SayaBlack", (0.10, 0.10, 0.13, 1.0), roughness=0.30)
    m_white = make_mat("SageoWhite", (0.92, 0.92, 0.95, 1.0), roughness=0.70)
    m_cap = make_mat("SayaSilver", (0.72, 0.75, 0.80, 1.0), roughness=0.35, metallic=0.8)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.042, depth=0.95, location=(0, 0, 0.0))
    saya = bpy.context.active_object
    saya.scale = (0.75, 1.15, 1.0)
    assign_mat(saya, m_black)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.048, depth=0.06, location=(0, 0, 0.46))
    assign_mat(bpy.context.active_object, m_cap)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.052, minor_radius=0.018, location=(0, 0, 0.26))
    assign_mat(bpy.context.active_object, m_white)

    export_glb("prop_saya.glb")


# ==============================================================================
# 4. 魔法使いのクリスタル魔導杖 (weapon_staff.glb) ＆ 星の魔法帽 (hat_wizard.glb)
# ==============================================================================
def build_staff_and_hat():
    # --- クリスタル魔導杖 ---
    clear_scene()
    m_wood = make_mat("StaffWood", (0.44, 0.27, 0.14, 1.0), roughness=0.82)
    m_crystal = make_mat(
        "MagicCrystal",
        (0.35, 0.85, 1.0, 0.92),
        roughness=0.10,
        emission=(0.25, 0.78, 1.0),
        emission_strength=2.2,
    )

    # ねじれた木の枝シャフト
    mesh = bpy.data.meshes.new("TwistedStaff")
    bm = bmesh.new()
    segs = 16
    sides = 8
    ring_verts = []
    for i in range(segs + 1):
        t = i / segs
        z = -0.35 + t * 1.35
        twist_r = 0.035 * math.sin(t * math.pi * 2.5)
        cx = twist_r
        cy = 0.03 * math.cos(t * math.pi * 2.0)
        if t > 0.78:
            # 先端でクリスタルを囲むようにカーブ
            arc = (t - 0.78) / 0.22
            cx += math.sin(arc * math.pi) * 0.13
        rad = 0.048 * (1.0 - t * 0.35)
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau
            ring.append(bm.verts.new((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad, z)))
        ring_verts.append(ring)
    for i in range(segs):
        for s in range(sides):
            bm.faces.new((ring_verts[i][s], ring_verts[i][(s + 1) % sides], ring_verts[i + 1][(s + 1) % sides], ring_verts[i + 1][s]))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    st_obj = bpy.data.objects.new("StaffWoodObj", mesh)
    bpy.context.collection.objects.link(st_obj)
    assign_mat(st_obj, m_wood)

    # 先端に浮かぶ八面体クリスタル
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14, location=(0.0, 0.0, 1.05))
    crys = bpy.context.active_object
    crys.scale = (0.85, 0.85, 1.45)
    assign_mat(crys, m_crystal, smooth=False)
    export_glb("weapon_staff.glb")

    # --- 星の魔法帽 (hat_wizard.glb) ---
    clear_scene()
    m_hat = make_mat("HatBlue", (0.23, 0.28, 0.62, 1.0), roughness=0.72)
    m_band = make_mat("HatBand", (0.42, 0.34, 0.74, 1.0), roughness=0.65)
    m_star = make_mat("HatStarGold", (0.98, 0.82, 0.25, 1.0), roughness=0.25, metallic=0.8, emission=(0.4, 0.3, 0.05), emission_strength=0.6)

    # 波打つ広いツバ＋先端が後ろ(-Y)へ可愛く折れ曲がるとんがりコーン
    mesh_h = bpy.data.meshes.new("WizardHatMesh")
    bm_h = bmesh.new()
    sides = 20
    profile = [
        (0.68, -0.04, 0.0),
        (0.52, 0.02, 0.0),
        (0.36, 0.04, 0.0),
        (0.33, 0.16, -0.01),
        (0.26, 0.34, -0.04),
        (0.17, 0.52, -0.11),
        (0.08, 0.64, -0.24),
        (0.02, 0.58, -0.36),
    ]
    rings = []
    for r_idx, (rad, z, off_y) in enumerate(profile):
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau
            wave = 0.025 * math.sin(ang * 3.0) if r_idx == 0 else 0.0
            ring.append(bm_h.verts.new((math.cos(ang) * rad, off_y + math.sin(ang) * rad, z + wave)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(sides):
            bm_h.faces.new((rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][(s + 1) % sides], rings[i + 1][s]))
    bm_h.normal_update()
    bm_h.to_mesh(mesh_h)
    bm_h.free()
    hat_obj = bpy.data.objects.new("WizardHat", mesh_h)
    bpy.context.collection.objects.link(hat_obj)
    assign_mat(hat_obj, m_hat)

    # リボンバンド
    bpy.ops.mesh.primitive_torus_add(major_radius=0.345, minor_radius=0.038, location=(0, 0, 0.08))
    assign_mat(bpy.context.active_object, m_band)

    # 正面(+Y側)の金星バッジ
    bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.095, depth=0.035, location=(0.0, 0.36, 0.11))
    star_b = bpy.context.active_object
    star_b.rotation_euler = (math.pi / 2.0, 0.0, 0.0)
    assign_mat(star_b, m_star, smooth=False)

    export_glb("hat_wizard.glb")


# ==============================================================================
# 5. 半透明コア付きスライム (enemy_slime_green.glb / enemy_slime_blue.glb)
# ==============================================================================
def build_slime(filename, body_rgb, core_rgb, cheek_rgb):
    clear_scene()
    m_gel = make_mat("SlimeGel", (body_rgb[0], body_rgb[1], body_rgb[2], 0.72), roughness=0.10)
    m_core = make_mat("SlimeCore", (core_rgb[0], core_rgb[1], core_rgb[2], 1.0), roughness=0.2, emission=core_rgb, emission_strength=2.4)
    m_eye = make_mat("SlimeEye", (0.08, 0.10, 0.12, 1.0), roughness=0.2)
    m_hi = make_mat("SlimeHi", (1.0, 1.0, 1.0, 1.0), roughness=0.1, emission=(1.0, 1.0, 1.0), emission_strength=1.2)
    m_cheek = make_mat("SlimeCheek", (cheek_rgb[0], cheek_rgb[1], cheek_rgb[2], 0.85), roughness=0.4)

    # おまんじゅう型ぷるぷるボディ（底が平らで上が少し丸く盛り上がる）
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.58, location=(0, 0, 0.42))
    body = bpy.context.active_object
    for v in body.data.vertices:
        if v.co.z < 0.0:
            v.co.z *= 0.52
            v.co.x *= 1.10
            v.co.y *= 1.10
        else:
            v.co.x *= 1.0 - v.co.z * 0.18
            v.co.y *= 1.0 - v.co.z * 0.18
    assign_mat(body, m_gel)

    # 内部の発光コア
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.17, location=(0, -0.04, 0.42))
    assign_mat(bpy.context.active_object, m_core)

    # 正面(+Y側 -> Godot -Z側)の可愛い瞳＆白ハイライト＆ほっぺ
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.078, location=(0.18 * sx, 0.49, 0.45))
        eye = bpy.context.active_object
        eye.scale = (0.9, 0.55, 1.15)
        assign_mat(eye, m_eye)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.028, location=(0.16 * sx, 0.535, 0.49))
        assign_mat(bpy.context.active_object, m_hi)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.055, location=(0.28 * sx, 0.47, 0.36))
        chk = bpy.context.active_object
        chk.scale = (1.2, 0.45, 0.75)
        assign_mat(chk, m_cheek)

    export_glb(filename)


# ==============================================================================
# 6. 森のキノコモンスター (enemy_mushroom.glb) — イラスト2段目を完全再現！
# ==============================================================================
def build_mushroom_monster():
    clear_scene()
    m_stem = make_mat("MushBody", (0.93, 0.85, 0.72, 1.0), roughness=0.78)
    m_cap = make_mat("MushCapRed", (0.86, 0.24, 0.18, 1.0), roughness=0.62)
    m_spot = make_mat("MushSpotWhite", (0.97, 0.95, 0.90, 1.0), roughness=0.70)
    m_leaf = make_mat("MushLeaf", (0.34, 0.64, 0.26, 1.0), roughness=0.72)
    m_bag = make_mat("MushBag", (0.28, 0.48, 0.22, 1.0), roughness=0.80)
    m_wood = make_mat("MushTwig", (0.42, 0.27, 0.15, 1.0), roughness=0.85)
    m_eye = make_mat("MushEye", (0.10, 0.08, 0.08, 1.0), roughness=0.25)

    # ぷっくりしたキノコの軸ボディ
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=0.34, location=(0, 0, 0.48))
    stem = bpy.context.active_object
    stem.scale = (1.0, 0.95, 1.25)
    assign_mat(stem, m_stem)

    # 短い可愛い両足・両腕
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.095, depth=0.24, location=(0.15 * sx, 0, 0.12))
        assign_mat(bpy.context.active_object, m_stem)

        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.09, location=(0.36 * sx, 0.04, 0.48))
        arm = bpy.context.active_object
        arm.scale = (1.4, 0.85, 0.85)
        assign_mat(arm, m_stem)

    # 首元の葉っぱ襟巻き（8枚の葉を放射状に配置）
    for i in range(8):
        ang = (i / 8.0) * math.tau
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.12, radius2=0.01, depth=0.24, location=(math.cos(ang) * 0.27, math.sin(ang) * 0.27, 0.56))
        lf = bpy.context.active_object
        lf.rotation_euler = (math.sin(ang) * 1.15, -math.cos(ang) * 1.15, ang)
        lf.scale = (1.0, 0.45, 1.0)
        assign_mat(lf, m_leaf, smooth=False)

    # 大きな赤いキノコ傘
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.62, location=(0, 0, 0.82))
    cap = bpy.context.active_object
    for v in cap.data.vertices:
        if v.co.z < 0.0:
            v.co.z *= 0.22
        else:
            v.co.z *= 0.82
    assign_mat(cap, m_cap)

    # 傘の上の白い水玉スポット
    spot_dirs = [
        (0.0, 0.36, 1.15, 0.12),
        (-0.34, 0.22, 1.04, 0.11),
        (0.35, 0.18, 1.05, 0.10),
        (-0.24, -0.32, 1.05, 0.11),
        (0.28, -0.28, 1.04, 0.11),
        (0.0, -0.02, 1.28, 0.10),
    ]
    for x, y, z, r in spot_dirs:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=r, location=(x, y, z))
        sp = bpy.context.active_object
        sp.scale = (1.0, 1.0, 0.45)
        assign_mat(sp, m_spot)

    # つぶらな瞳 (+Y 正面)
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.048, location=(0.12 * sx, 0.31, 0.68))
        assign_mat(bpy.context.active_object, m_eye)

    # 緑の肩掛けポシェット
    bpy.ops.mesh.primitive_cube_add(size=0.16, location=(-0.27, 0.16, 0.36))
    assign_mat(bpy.context.active_object, m_bag, smooth=False)

    # 右手の小枝の杖
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.032, depth=0.72, location=(0.46, 0.10, 0.44))
    assign_mat(bpy.context.active_object, m_wood)

    export_glb("enemy_mushroom.glb")


# ==============================================================================
# 7. 【RAID BOSS】古代守護ゴーレム (boss_golem.glb) — イラスト3段目の2.8m巨岩ゴーレム！
# ==============================================================================
def build_ancient_golem():
    clear_scene()
    m_rock = make_mat("GolemStone", (0.44, 0.41, 0.37, 1.0), roughness=0.88)
    m_dark_rock = make_mat("GolemDarkStone", (0.31, 0.29, 0.27, 1.0), roughness=0.90)
    m_moss = make_mat("GolemMoss", (0.36, 0.56, 0.24, 1.0), roughness=0.92)
    m_gold_rune = make_mat("GolemGoldRune", (0.95, 0.76, 0.24, 1.0), roughness=0.35, metallic=0.7, emission=(0.55, 0.38, 0.05), emission_strength=1.2)
    m_core_red = make_mat("GolemRedCore", (1.0, 0.16, 0.18, 1.0), roughness=0.12, emission=(1.0, 0.12, 0.14), emission_strength=3.2)
    m_eye_glow = make_mat("GolemEyeOrange", (1.0, 0.65, 0.12, 1.0), roughness=0.15, emission=(1.0, 0.55, 0.08), emission_strength=2.8)

    # 胸・胴体（多面体ロックブロック）
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.95, location=(0, 0, 1.65))
    chest = bpy.context.active_object
    chest.scale = (1.18, 0.78, 0.92)
    assign_mat(chest, m_rock, smooth=False)

    # 腰岩
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.58, location=(0, 0, 0.95))
    waist = bpy.context.active_object
    waist.scale = (1.05, 0.80, 0.70)
    assign_mat(waist, m_dark_rock, smooth=False)

    # 胸中央の真っ赤に輝く八面体クリスタルコア (+Y 正面)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.32, location=(0, 0.68, 1.66))
    core = bpy.context.active_object
    core.scale = (0.78, 0.55, 1.22)
    assign_mat(core, m_core_red, smooth=False)

    # 岩の頭部＋光るオレンジの双眸
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.44, location=(0, 0.12, 2.45))
    head = bpy.context.active_object
    head.scale = (1.0, 0.92, 0.95)
    assign_mat(head, m_rock, smooth=False)

    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cube_add(size=0.11, location=(0.14 * sx, 0.48, 2.46))
        eye = bpy.context.active_object
        eye.scale = (1.3, 0.5, 0.65)
        assign_mat(eye, m_eye_glow, smooth=False)

    # 背中の3連岩スパイク (-Y 背面)
    for idx, hz in enumerate([2.15, 1.75, 1.35]):
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.20, radius2=0.02, depth=0.42, location=(0, -0.74, hz))
        sp = bpy.context.active_object
        sp.rotation_euler = (-1.35, 0, 0)
        assign_mat(sp, m_dark_rock, smooth=False)

    # 両肩アーマー＋苔＋巨大な両腕＋金色の古代紋様＋太い両脚
    for sx in [-1.0, 1.0]:
        # 肩岩
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.56, location=(1.18 * sx, 0.0, 2.05))
        sh = bpy.context.active_object
        sh.scale = (1.05, 0.95, 0.85)
        assign_mat(sh, m_rock, smooth=False)

        # 肩の上の緑の苔
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.38, location=(1.18 * sx, 0.05, 2.38))
        ms = bpy.context.active_object
        ms.scale = (1.1, 0.9, 0.42)
        assign_mat(ms, m_moss, smooth=False)

        # 前腕・巨拳
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.52, location=(1.42 * sx, 0.14, 1.15))
        fore = bpy.context.active_object
        fore.scale = (0.88, 0.88, 1.35)
        assign_mat(fore, m_rock, smooth=False)

        # 前腕の金色の古代魔導ライン
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(1.55 * sx, 0.36, 1.18))
        rune = bpy.context.active_object
        rune.scale = (0.28, 0.12, 0.55)
        assign_mat(rune, m_gold_rune, smooth=False)

        # どっしりした岩の脚
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.46, location=(0.56 * sx, 0.0, 0.44))
        leg = bpy.context.active_object
        leg.scale = (0.92, 0.98, 1.12)
        assign_mat(leg, m_dark_rock, smooth=False)

    export_glb("boss_golem.glb")


if __name__ == "__main__":
    build_sword()
    build_shield()
    build_katana_and_saya()
    build_staff_and_hat()
    build_slime("enemy_slime_green.glb", (0.28, 0.88, 0.34), (0.55, 1.0, 0.45), (0.98, 0.52, 0.58))
    build_slime("enemy_slime_blue.glb", (0.24, 0.70, 0.98), (0.55, 0.92, 1.0), (0.45, 0.88, 1.0))
    build_mushroom_monster()
    build_ancient_golem()
    print("=== ALL 9 GLB MODELS GENERATED SUCCESSFULLY ===")
