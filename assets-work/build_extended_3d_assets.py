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
    if mat.node_tree is None:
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


def create_tube_along_points(name, points, radii, sides, mat, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    n = len(points)
    for i in range(n):
        p = points[i]
        r = radii[i]
        if i < n - 1:
            nx, ny, nz = points[i + 1][0] - p[0], points[i + 1][1] - p[1], points[i + 1][2] - p[2]
        else:
            nx, ny, nz = p[0] - points[i - 1][0], p[1] - points[i - 1][1], p[2] - points[i - 1][2]
        t_len = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
        tx, ty, tz = nx / t_len, ny / t_len, nz / t_len
        # Build orthonormal basis (u, v) perpendicular to tangent
        if abs(tz) < 0.9:
            ux, uy, uz = -ty, tx, 0.0
        else:
            ux, uy, uz = 0.0, -tz, ty
        u_len = math.sqrt(ux * ux + uy * uy + uz * uz) or 1.0
        ux, uy, uz = ux / u_len, uy / u_len, uz / u_len
        vx = ty * uz - tz * uy
        vy = tz * ux - tx * uz
        vz = tx * uy - ty * ux
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            ring.append(bm.verts.new((
                p[0] + (ux * ca + vx * sa) * r,
                p[1] + (uy * ca + vy * sa) * r,
                p[2] + (uz * ca + vz * sa) * r,
            )))
        rings.append(ring)
    for i in range(n - 1):
        for s in range(sides):
            s2 = (s + 1) % sides
            bm.faces.new((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    assign_mat(obj, mat, smooth=smooth)
    return obj


# ==============================================================================
# (A) 専用3D武器・道具モデル (12種)
# 座標系: Blender +Z = Godot +Y(上), Blender +Y = Godot -Z(前方)
# ==============================================================================

def build_flame_blade():
    clear_scene()
    m_core = make_mat("FlameBladeCore", (0.28, 0.14, 0.12, 1.0), roughness=0.30, metallic=0.80)
    m_edge = make_mat("FlameEdge", (1.0, 0.36, 0.08, 1.0), roughness=0.18, emission=(1.0, 0.32, 0.06), emission_strength=2.6)
    m_gold = make_mat("FlameGold", (0.95, 0.72, 0.20, 1.0), roughness=0.28, metallic=0.85)
    m_grip = make_mat("FlameGrip", (0.22, 0.10, 0.08, 1.0), roughness=0.80)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.048, depth=0.34, location=(0, 0, -0.02))
    assign_mat(bpy.context.active_object, m_grip)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.075, location=(0, 0, -0.21))
    assign_mat(bpy.context.active_object, m_edge, smooth=False)

    # 翼状ゴールドクロスガード
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.17))
    g = bpy.context.active_object
    g.scale = (0.30, 0.07, 0.055)
    assign_mat(g, m_gold, smooth=False)
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.065, radius2=0.01, depth=0.18, location=(0.30 * sx, 0, 0.22))
        wing = bpy.context.active_object
        wing.rotation_euler = (0.0, -0.95 * sx, 0.0)
        assign_mat(wing, m_gold, smooth=False)

    # 幅広メインブレード（暗い黒鉄芯）
    mesh = bpy.data.meshes.new("FlameCoreBlade")
    bm = bmesh.new()
    b_pts = [(-0.11, 0, 0.20), (0, -0.036, 0.20), (0.11, 0, 0.20), (0, 0.036, 0.20)]
    m_pts = [(-0.125, 0, 1.02), (0, -0.032, 1.02), (0.125, 0, 1.02), (0, 0.032, 1.02)]
    bv = [bm.verts.new(p) for p in b_pts]
    mv = [bm.verts.new(p) for p in m_pts]
    tip = bm.verts.new((0, 0, 1.36))
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((bv[i], bv[j], mv[j], mv[i]))
        bm.faces.new((mv[i], mv[j], tip))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    core_obj = bpy.data.objects.new("FlameCoreObj", mesh)
    bpy.context.collection.objects.link(core_obj)
    assign_mat(core_obj, m_core, smooth=False)

    # 赤橙色に発光する炎の刃エッジ×2
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.125 * sx, 0, 0.68))
        ed = bpy.context.active_object
        ed.scale = (0.025, 0.022, 0.42)
        assign_mat(ed, m_edge, smooth=False)
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.045, radius2=0.008, depth=0.34, location=(0.075 * sx, 0, 1.18))
        sp = bpy.context.active_object
        sp.rotation_euler = (0.0, 0.35 * sx, 0.0)
        assign_mat(sp, m_edge, smooth=False)

    export_glb("weapon_flame_blade.glb")


def build_bow():
    clear_scene()
    m_wood = make_mat("BowWood", (0.52, 0.32, 0.15, 1.0), roughness=0.72)
    m_gold = make_mat("BowTrimGold", (0.92, 0.74, 0.24, 1.0), roughness=0.32, metallic=0.80)
    m_string = make_mat("BowString", (0.95, 0.95, 0.92, 1.0), roughness=0.55)
    m_feather = make_mat("ArrowFeather", (0.30, 0.85, 0.42, 1.0), roughness=0.70)
    m_tip = make_mat("ArrowTip", (0.85, 0.88, 0.94, 1.0), roughness=0.25, metallic=0.90)

    # カーブした木製弓（+Y側が前方）
    pts = []
    radii = []
    segs = 14
    for i in range(segs + 1):
        t = (i / segs) * 2.0 - 1.0  # -1..1
        z = t * 0.62
        y = 0.26 * (1.0 - t * t) - 0.04
        # 端を少し前へ反らすリカーブ形状
        if abs(t) > 0.72:
            y += ((abs(t) - 0.72) / 0.28) * 0.09
        pts.append((0.0, y, z))
        radii.append(0.042 * (1.0 - 0.42 * abs(t)))
    create_tube_along_points("BowArc", pts, radii, 10, m_wood)

    # 握り革＆金バンド
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.048, depth=0.18, location=(0, 0.22, 0))
    assign_mat(bpy.context.active_object, m_gold)

    # 白い弦
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.008, depth=1.22, location=(0, 0.01, 0))
    assign_mat(bpy.context.active_object, m_string)

    # つがえた羽根付きの矢（+Y前方へ伸びる）
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.014, depth=0.72, location=(0, 0.36, 0.04))
    shaft = bpy.context.active_object
    shaft.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(shaft, m_wood)

    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.042, radius2=0.005, depth=0.14, location=(0, 0.75, 0.04))
    atip = bpy.context.active_object
    atip.rotation_euler = (-math.pi / 2.0, 0, 0)
    assign_mat(atip, m_tip, smooth=False)

    for sz in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.06, 0.04 + 0.03 * sz))
        fe = bpy.context.active_object
        fe.scale = (0.008, 0.065, 0.025)
        assign_mat(fe, m_feather, smooth=False)

    export_glb("weapon_bow.glb")


def build_scepter():
    clear_scene()
    m_gold = make_mat("ScepterGold", (0.96, 0.78, 0.26, 1.0), roughness=0.25, metallic=0.88)
    m_ivory = make_mat("ScepterIvory", (0.94, 0.90, 0.80, 1.0), roughness=0.45)
    m_star = make_mat("ScepterStar", (1.0, 0.92, 0.36, 1.0), roughness=0.12, emission=(1.0, 0.86, 0.28), emission_strength=2.6)

    # 錫杖シャフト
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.036, depth=1.18, location=(0, 0, 0.30))
    assign_mat(bpy.context.active_object, m_ivory)
    for hz in [-0.28, 0.22, 0.84]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.052, minor_radius=0.018, location=(0, 0, hz))
        assign_mat(bpy.context.active_object, m_gold)

    # 先端の金色リング装飾
    bpy.ops.mesh.primitive_torus_add(major_radius=0.22, minor_radius=0.032, location=(0, 0, 1.08))
    ring = bpy.context.active_object
    ring.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(ring, m_gold)

    # 中央に輝く星クリスタル
    for idx in range(2):
        rot_y = 0.0 if idx == 0 else math.pi / 4.0
        for k in range(2):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.08))
            ray = bpy.context.active_object
            ray.scale = (0.032, 0.032, 0.14 if idx == 0 else 0.09)
            ray.rotation_euler = (0, rot_y + k * math.pi / 2.0, 0)
            assign_mat(ray, m_star, smooth=False)

    export_glb("weapon_scepter.glb")


def build_dagger():
    clear_scene()
    m_blade = make_mat("DaggerMetal", (0.28, 0.26, 0.36, 1.0), roughness=0.22, metallic=0.90)
    m_edge = make_mat("DaggerPurpleEdge", (0.72, 0.32, 1.0, 1.0), roughness=0.18, emission=(0.68, 0.26, 1.0), emission_strength=2.2)
    m_grip = make_mat("DaggerGrip", (0.14, 0.12, 0.18, 1.0), roughness=0.80)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.032, depth=0.22, location=(0, 0, -0.02))
    assign_mat(bpy.context.active_object, m_grip)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.10))
    g = bpy.context.active_object
    g.scale = (0.13, 0.04, 0.025)
    assign_mat(g, m_edge, smooth=False)

    # 鋭い反り短剣ブレード
    mesh = bpy.data.meshes.new("DaggerBlade")
    bm = bmesh.new()
    segs = 6
    rings = []
    for i in range(segs + 1):
        t = i / segs
        z = 0.11 + t * 0.48
        cy = math.sin(t * math.pi) * 0.045
        w = 0.055 * (1.0 - t * 0.45)
        rings.append([
            bm.verts.new((0, cy + w, z)),
            bm.verts.new((-0.018, cy, z)),
            bm.verts.new((0, cy - w, z)),
            bm.verts.new((0.018, cy, z)),
        ])
    for i in range(segs):
        for k in range(4):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % 4], rings[i + 1][(k + 1) % 4], rings[i + 1][k]))
    tip = bm.verts.new((0, -0.02, 0.68))
    for k in range(4):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % 4], tip))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    bobj = bpy.data.objects.new("DaggerBladeObj", mesh)
    bpy.context.collection.objects.link(bobj)
    assign_mat(bobj, m_blade, smooth=False)

    # 紫の発光エッジライン
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.068, 0.36))
    ed = bpy.context.active_object
    ed.scale = (0.010, 0.012, 0.22)
    assign_mat(ed, m_edge, smooth=False)

    export_glb("weapon_dagger.glb")


def build_grimoire():
    clear_scene()
    m_cover = make_mat("GrimCover", (0.16, 0.36, 0.56, 1.0), roughness=0.55)
    m_gold = make_mat("GrimGold", (0.95, 0.78, 0.26, 1.0), roughness=0.28, metallic=0.82)
    m_page = make_mat("GrimPage", (0.96, 0.93, 0.84, 1.0), roughness=0.85)
    m_spirit = make_mat("SpiritOrb", (0.30, 0.96, 0.95, 0.92), roughness=0.10, emission=(0.25, 0.95, 0.92), emission_strength=2.8)

    # 開いた本（左右表紙＋ページ）
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.13 * sx, 0.0, 0.02))
        cov = bpy.context.active_object
        cov.scale = (0.13, 0.20, 0.02)
        cov.rotation_euler = (0.0, -0.35 * sx, 0.0)
        assign_mat(cov, m_cover, smooth=False)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.12 * sx, 0.0, 0.045))
        pg = bpy.context.active_object
        pg.scale = (0.11, 0.18, 0.02)
        pg.rotation_euler = (0.0, -0.35 * sx, 0.0)
        assign_mat(pg, m_page, smooth=False)

    # 背表紙金飾り
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.032, depth=0.40, location=(0, 0, -0.02))
    spine = bpy.context.active_object
    spine.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(spine, m_gold)

    # 本の上に浮かぶシアン発光の精霊オーブ＆光輪
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.11, location=(0, 0, 0.34))
    assign_mat(bpy.context.active_object, m_spirit)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.014, location=(0, 0, 0.34))
    halo = bpy.context.active_object
    halo.rotation_euler = (0.35, 0.2, 0)
    assign_mat(halo, m_gold)

    export_glb("weapon_grimoire.glb")


def build_hammer():
    clear_scene()
    m_wood = make_mat("HamWood", (0.46, 0.28, 0.14, 1.0), roughness=0.80)
    m_iron = make_mat("HamIron", (0.36, 0.39, 0.45, 1.0), roughness=0.35, metallic=0.85)
    m_gold = make_mat("HamGold", (0.94, 0.74, 0.24, 1.0), roughness=0.30, metallic=0.82)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.02, location=(0, 0, 0.28))
    assign_mat(bpy.context.active_object, m_wood)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.78))
    head = bpy.context.active_object
    head.scale = (0.19, 0.30, 0.18)
    assign_mat(head, m_iron, smooth=False)

    # 打撃面の金帯＆凸キャップ
    for sy in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.19, depth=0.06, location=(0, 0.30 * sy, 0.78))
        cap = bpy.context.active_object
        cap.rotation_euler = (math.pi / 2.0, 0, 0)
        assign_mat(cap, m_gold, smooth=False)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.78))
    band = bpy.context.active_object
    band.scale = (0.205, 0.06, 0.195)
    assign_mat(band, m_gold, smooth=False)

    export_glb("weapon_hammer.glb")


def build_flask():
    clear_scene()
    m_glass = make_mat("FlaskGlass", (0.88, 0.96, 1.0, 0.36), roughness=0.08)
    m_liquid = make_mat("FlaskLiquid", (0.28, 0.98, 0.42, 0.95), roughness=0.15, emission=(0.24, 0.95, 0.38), emission_strength=2.2)
    m_cork = make_mat("FlaskCork", (0.62, 0.42, 0.22, 1.0), roughness=0.88)

    # 中の発光薬液
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.165, location=(0, 0, 0.04))
    liq = bpy.context.active_object
    liq.scale = (1.0, 1.0, 0.85)
    assign_mat(liq, m_liquid)

    # 丸底ガラス
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=14, radius=0.205, location=(0, 0, 0.07))
    assign_mat(bpy.context.active_object, m_glass)

    # 首＆口リング
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.072, depth=0.18, location=(0, 0, 0.30))
    assign_mat(bpy.context.active_object, m_glass)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.078, minor_radius=0.018, location=(0, 0, 0.39))
    assign_mat(bpy.context.active_object, m_glass)

    # コルク栓
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.062, depth=0.09, location=(0, 0, 0.43))
    assign_mat(bpy.context.active_object, m_cork)

    export_glb("weapon_flask.glb")


def build_fan():
    clear_scene()
    m_paper = make_mat("FanPurple", (0.62, 0.30, 0.88, 1.0), roughness=0.58)
    m_gold = make_mat("FanGold", (0.95, 0.78, 0.25, 1.0), roughness=0.28, metallic=0.82)
    m_talisman = make_mat("OfudaWhite", (0.98, 0.96, 0.90, 1.0), roughness=0.5, emission=(0.88, 0.72, 1.0), emission_strength=1.2)
    m_red = make_mat("OfudaRed", (0.90, 0.22, 0.22, 1.0), roughness=0.4, emission=(0.8, 0.15, 0.15), emission_strength=1.0)

    # 扇骨（7本を放射状に展開）
    for i in range(7):
        t = (i / 6.0) * 2.0 - 1.0  # -1..1
        ang = t * 0.95
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(math.sin(ang) * 0.22, 0.0, math.cos(ang) * 0.22))
        rib = bpy.context.active_object
        rib.scale = (0.014, 0.024, 0.24)
        rib.rotation_euler = (0.0, ang, 0.0)
        assign_mat(rib, m_gold, smooth=False)

    # 扇面（開いた半円パネル）
    mesh = bpy.data.meshes.new("FanLeaf")
    bm = bmesh.new()
    inner_v = []
    outer_v = []
    for i in range(13):
        t = (i / 12.0) * 2.0 - 1.0
        ang = t * 0.96
        inner_v.append(bm.verts.new((math.sin(ang) * 0.14, 0.0, math.cos(ang) * 0.14)))
        outer_v.append(bm.verts.new((math.sin(ang) * 0.44, 0.0, math.cos(ang) * 0.44)))
    for i in range(12):
        bm.faces.new((inner_v[i], outer_v[i], outer_v[i + 1], inner_v[i + 1]))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    fobj = bpy.data.objects.new("FanLeafObj", mesh)
    bpy.context.collection.objects.link(fobj)
    assign_mat(fobj, m_paper, smooth=False)

    # 前に浮かぶ発光式符（お札）
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.20, 0.36))
    of = bpy.context.active_object
    of.scale = (0.07, 0.008, 0.16)
    of.rotation_euler = (0.15, 0.22, 0.0)
    assign_mat(of, m_talisman, smooth=False)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.21, 0.36))
    mk = bpy.context.active_object
    mk.scale = (0.025, 0.008, 0.11)
    mk.rotation_euler = (0.15, 0.22, 0.0)
    assign_mat(mk, m_red, smooth=False)

    export_glb("weapon_fan.glb")


def build_rifle():
    clear_scene()
    # +Y(Godot -Z前方)に銃口を向ける
    m_gun = make_mat("RifleGunmetal", (0.28, 0.31, 0.37, 1.0), roughness=0.35, metallic=0.85)
    m_brass = make_mat("RifleBrass", (0.86, 0.62, 0.22, 1.0), roughness=0.30, metallic=0.85)
    m_wood = make_mat("RifleStock", (0.48, 0.30, 0.16, 1.0), roughness=0.75)
    m_core = make_mat("RifleCyanCore", (0.22, 0.90, 1.0, 1.0), roughness=0.12, emission=(0.18, 0.85, 1.0), emission_strength=2.8)

    # 本体フレーム
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.16, 0.06))
    body = bpy.context.active_object
    body.scale = (0.07, 0.26, 0.085)
    assign_mat(body, m_gun, smooth=False)

    # ストック（後部木製台尻）
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -0.22, 0.02))
    stk = bpy.context.active_object
    stk.scale = (0.055, 0.16, 0.075)
    stk.rotation_euler = (0.15, 0, 0)
    assign_mat(stk, m_wood, smooth=False)

    # グリップ
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -0.02, -0.06))
    grp = bpy.context.active_object
    grp.scale = (0.04, 0.045, 0.10)
    grp.rotation_euler = (-0.25, 0, 0)
    assign_mat(grp, m_wood, smooth=False)

    # 砲身＆真鍮マズル
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.042, depth=0.52, location=(0, 0.56, 0.07))
    brl = bpy.context.active_object
    brl.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(brl, m_gun)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.058, depth=0.10, location=(0, 0.80, 0.07))
    mz = bpy.context.active_object
    mz.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(mz, m_brass)

    # 発光魔導エネルギーコア
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.052, depth=0.28, location=(0, 0.24, 0.07))
    ec = bpy.context.active_object
    ec.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(ec, m_core)

    # 上部スコープ
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.032, depth=0.24, location=(0, 0.16, 0.18))
    sc = bpy.context.active_object
    sc.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(sc, m_brass)

    export_glb("weapon_rifle.glb")


def build_pan():
    clear_scene()
    m_iron = make_mat("PanIron", (0.18, 0.19, 0.22, 1.0), roughness=0.45, metallic=0.80)
    m_wood = make_mat("PanWood", (0.56, 0.34, 0.16, 1.0), roughness=0.78)
    m_white = make_mat("EggWhite", (0.98, 0.97, 0.94, 1.0), roughness=0.45)
    m_yolk = make_mat("EggYolk", (1.0, 0.72, 0.12, 1.0), roughness=0.30)

    # 木柄（+Y側へパンが伸びる）
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.038, depth=0.36, location=(0, 0.08, 0.0))
    hd = bpy.context.active_object
    hd.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(hd, m_wood)

    # フライパン本体（底＋立ち上がりリム）
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.27, depth=0.04, location=(0, 0.44, -0.02))
    assign_mat(bpy.context.active_object, m_iron)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.26, minor_radius=0.035, location=(0, 0.44, 0.02))
    assign_mat(bpy.context.active_object, m_iron)

    # 可愛い目玉焼きアクセント
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.14, depth=0.02, location=(0.01, 0.44, 0.01))
    ew = bpy.context.active_object
    ew.scale = (1.1, 0.92, 1.0)
    assign_mat(ew, m_white)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.068, location=(0.02, 0.45, 0.025))
    yk = bpy.context.active_object
    yk.scale = (1.0, 1.0, 0.55)
    assign_mat(yk, m_yolk)

    export_glb("weapon_pan.glb")


def build_rod():
    clear_scene()
    m_bamboo = make_mat("RodBamboo", (0.76, 0.56, 0.28, 1.0), roughness=0.65)
    m_reel = make_mat("RodReel", (0.72, 0.76, 0.82, 1.0), roughness=0.30, metallic=0.85)
    m_line = make_mat("FishingLine", (0.94, 0.96, 1.0, 0.75), roughness=0.30)
    m_bob_r = make_mat("BobberRed", (0.95, 0.22, 0.18, 1.0), roughness=0.28)
    m_bob_w = make_mat("BobberWhite", (0.98, 0.98, 0.98, 1.0), roughness=0.30)

    # しなる竹竿
    pts = []
    radii = []
    for i in range(11):
        t = i / 10.0
        pts.append((0.0, t * t * 0.26, -0.15 + t * 1.48))
        radii.append(0.032 * (1.0 - t * 0.68))
    create_tube_along_points("RodShaft", pts, radii, 8, m_bamboo)

    # リール
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.055, depth=0.06, location=(0.05, 0.04, 0.12))
    rl = bpy.context.active_object
    rl.rotation_euler = (0, math.pi / 2.0, 0)
    assign_mat(rl, m_reel)

    # 垂れ下がる釣り糸＆赤白ウキ
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.005, depth=0.45, location=(0, 0.26, 1.10))
    assign_mat(bpy.context.active_object, m_line)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.052, location=(0, 0.26, 0.86))
    assign_mat(bpy.context.active_object, m_bob_r)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.048, location=(0, 0.26, 0.81))
    assign_mat(bpy.context.active_object, m_bob_w)

    export_glb("weapon_rod.glb")


def build_pickaxe():
    clear_scene()
    m_wood = make_mat("PickWood", (0.48, 0.30, 0.15, 1.0), roughness=0.80)
    m_steel = make_mat("PickSteel", (0.64, 0.69, 0.76, 1.0), roughness=0.30, metallic=0.88)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.038, depth=1.05, location=(0, 0, 0.26))
    assign_mat(bpy.context.active_object, m_wood)

    # 曲線鉄刃
    pts = []
    radii = []
    for i in range(11):
        t = (i / 10.0) * 2.0 - 1.0  # -1..1
        y = t * 0.44
        z = 0.76 - (t * t) * 0.14
        pts.append((0.0, y, z))
        radii.append(0.062 * (1.0 - 0.78 * abs(t)))
    create_tube_along_points("PickHead", pts, radii, 6, m_steel, smooth=False)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.76))
    hub = bpy.context.active_object
    hub.scale = (0.065, 0.08, 0.075)
    assign_mat(hub, m_steel, smooth=False)

    export_glb("weapon_pickaxe.glb")


# ==============================================================================
# (B) 全職業専用 3D頭装備・帽子モデル (7種)
# 頭の中心付近を原点にし、正面は Blender +Y (= Godot -Z)
# ==============================================================================

def build_hat_ranger():
    clear_scene()
    m_green = make_mat("RangerGreen", (0.18, 0.50, 0.26, 1.0), roughness=0.76)
    m_band = make_mat("RangerBand", (0.42, 0.24, 0.12, 1.0), roughness=0.72)
    m_feather = make_mat("RangerFeather", (0.94, 0.28, 0.22, 1.0), roughness=0.58)

    # 斜めツバ＆三角形に近いおしゃれなレンジャー帽
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.52, depth=0.045, location=(0, 0.0, 0.02))
    brim = bpy.context.active_object
    brim.scale = (0.88, 1.15, 1.0)
    brim.rotation_euler = (-0.08, 0.0, 0.0)
    assign_mat(brim, m_green)

    bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=0.36, radius2=0.10, depth=0.42, location=(0, -0.04, 0.22))
    crown = bpy.context.active_object
    crown.scale = (0.92, 1.12, 1.0)
    crown.rotation_euler = (-0.28, 0.0, 0.0)
    assign_mat(crown, m_green)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.34, minor_radius=0.032, location=(0, -0.01, 0.08))
    assign_mat(bpy.context.active_object, m_band)

    # 赤い羽根飾り
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.065, radius2=0.01, depth=0.42, location=(-0.34, -0.08, 0.26))
    fe = bpy.context.active_object
    fe.scale = (0.45, 1.0, 1.0)
    fe.rotation_euler = (-0.45, -0.35, 0.0)
    assign_mat(fe, m_feather, smooth=False)

    export_glb("hat_ranger.glb")


def build_hat_paladin_helm():
    clear_scene()
    m_silver = make_mat("HelmSilver", (0.82, 0.86, 0.92, 1.0), roughness=0.22, metallic=0.88)
    m_gold = make_mat("HelmGold", (0.96, 0.78, 0.24, 1.0), roughness=0.25, metallic=0.85)
    m_plume = make_mat("HelmPlumeRed", (0.90, 0.18, 0.18, 1.0), roughness=0.68)

    # 顔が見えるオープンフェイス銀兜ドーム
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=12, radius=0.42, location=(0, -0.02, 0.05))
    dome = bpy.context.active_object
    for v in dome.data.vertices:
        if v.co.z < -0.14:
            v.co.z = -0.14
        if v.co.y > 0.22 and v.co.z < 0.08:
            v.co.y *= 0.85
    assign_mat(dome, m_silver)

    # 金縁額ガード
    bpy.ops.mesh.primitive_torus_add(major_radius=0.40, minor_radius=0.032, location=(0, -0.02, -0.04))
    assign_mat(bpy.context.active_object, m_gold)

    # 額中央の十字クレスト
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0.36, 0.12))
    c1 = bpy.context.active_object
    c1.scale = (0.04, 0.04, 0.14)
    assign_mat(c1, m_gold, smooth=False)

    # 頭頂部の赤い羽根プルーム（クレスト）
    for idx in range(5):
        t = idx / 4.0
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.14 - t * 0.025, location=(0, 0.18 - t * 0.20, 0.48 - t * 0.08))
        pl = bpy.context.active_object
        pl.scale = (0.45, 1.15, 0.95)
        assign_mat(pl, m_plume)

    export_glb("hat_paladin_helm.glb")


def build_hat_chef():
    clear_scene()
    m_white = make_mat("ChefWhite", (0.98, 0.97, 0.95, 1.0), roughness=0.72)
    m_band = make_mat("ChefBand", (0.90, 0.88, 0.84, 1.0), roughness=0.75)

    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.35, depth=0.22, location=(0, 0, 0.08))
    assign_mat(bpy.context.active_object, m_band)

    # ふっくら雲のようなトックブランシュ
    puffs = [
        (0.0, 0.0, 0.32, 0.28),
        (0.20, 0.0, 0.30, 0.20),
        (-0.20, 0.0, 0.30, 0.20),
        (0.0, 0.20, 0.30, 0.20),
        (0.0, -0.20, 0.30, 0.20),
        (0.14, 0.14, 0.32, 0.18),
        (-0.14, 0.14, 0.32, 0.18),
        (0.14, -0.14, 0.32, 0.18),
        (-0.14, -0.14, 0.32, 0.18),
    ]
    for x, y, z, r in puffs:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=r, location=(x, y, z))
        assign_mat(bpy.context.active_object, m_white)

    export_glb("hat_chef.glb")


def build_hat_straw():
    clear_scene()
    m_straw = make_mat("StrawYellow", (0.92, 0.78, 0.38, 1.0), roughness=0.82)
    m_ribbon = make_mat("StrawRedRibbon", (0.86, 0.24, 0.20, 1.0), roughness=0.65)

    # 広いツバ
    bpy.ops.mesh.primitive_cylinder_add(vertices=22, radius=0.64, depth=0.04, location=(0, 0, 0.02))
    assign_mat(bpy.context.active_object, m_straw)
    # クラウン
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.35, depth=0.28, location=(0, 0, 0.16))
    assign_mat(bpy.context.active_object, m_straw)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=0.35, location=(0, 0, 0.26))
    top = bpy.context.active_object
    top.scale = (1.0, 1.0, 0.40)
    assign_mat(top, m_straw)
    # 赤いリボン帯
    bpy.ops.mesh.primitive_torus_add(major_radius=0.355, minor_radius=0.036, location=(0, 0, 0.08))
    assign_mat(bpy.context.active_object, m_ribbon)

    export_glb("hat_straw.glb")


def build_hat_goggles():
    clear_scene()
    m_leather = make_mat("GogLeather", (0.38, 0.22, 0.12, 1.0), roughness=0.82)
    m_brass = make_mat("GogBrass", (0.88, 0.64, 0.22, 1.0), roughness=0.28, metallic=0.85)
    m_lens = make_mat("GogLens", (0.28, 0.90, 1.0, 0.92), roughness=0.10, emission=(0.24, 0.85, 1.0), emission_strength=2.2)

    # 頭をぐるっと囲む革バンド
    bpy.ops.mesh.primitive_torus_add(major_radius=0.39, minor_radius=0.035, location=(0, 0, 0.02))
    assign_mat(bpy.context.active_object, m_leather)

    # 額 (+Y正面) の真鍮ゴーグルレンズ×2
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.125, depth=0.09, location=(0.14 * sx, 0.37, 0.04))
        rim = bpy.context.active_object
        rim.rotation_euler = (math.pi / 2.0, 0.0, -0.22 * sx)
        assign_mat(rim, m_brass)

        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.092, depth=0.10, location=(0.145 * sx, 0.38, 0.04))
        ln = bpy.context.active_object
        ln.rotation_euler = (math.pi / 2.0, 0.0, -0.22 * sx)
        assign_mat(ln, m_lens)

    export_glb("hat_goggles.glb")


def build_hat_eboshi():
    clear_scene()
    m_black = make_mat("EboshiBlack", (0.12, 0.11, 0.16, 1.0), roughness=0.52)
    m_gold = make_mat("EboshiGold", (0.94, 0.76, 0.24, 1.0), roughness=0.32, metallic=0.80)
    m_purple = make_mat("EboshiPurple", (0.58, 0.26, 0.86, 1.0), roughness=0.62)

    # 高く折れた伝統的な烏帽子
    pts = [
        (0, 0.0, 0.0),
        (0, -0.02, 0.26),
        (0, -0.08, 0.50),
        (0, -0.18, 0.62),
    ]
    radii = [0.34, 0.25, 0.16, 0.08]
    eb = create_tube_along_points("EboshiBody", pts, radii, 10, m_black)
    eb.scale = (0.72, 1.12, 1.0)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.31, minor_radius=0.028, location=(0, 0, 0.05))
    assign_mat(bpy.context.active_object, m_purple)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.22, minor_radius=0.022, location=(0, -0.03, 0.32))
    assign_mat(bpy.context.active_object, m_gold)

    export_glb("hat_eboshi.glb")


def build_hat_circlet():
    clear_scene()
    m_gold = make_mat("CircletGold", (0.98, 0.80, 0.26, 1.0), roughness=0.22, metallic=0.88)
    m_gem = make_mat("CircletGem", (1.0, 0.94, 0.42, 1.0), roughness=0.10, emission=(1.0, 0.88, 0.30), emission_strength=2.5)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.39, minor_radius=0.026, location=(0, 0, 0.0))
    assign_mat(bpy.context.active_object, m_gold)

    # 額 (+Y正面) の黄金ティアラアーチ＋星宝石
    for sx in [-1.0, 1.0]:
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.055, radius2=0.01, depth=0.20, location=(0.11 * sx, 0.38, 0.08))
        sp = bpy.context.active_object
        sp.rotation_euler = (0.0, 0.42 * sx, 0.0)
        assign_mat(sp, m_gold, smooth=False)

    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.09, location=(0, 0.40, 0.11))
    gm = bpy.context.active_object
    gm.scale = (0.85, 0.50, 1.25)
    assign_mat(gm, m_gem, smooth=False)

    export_glb("hat_circlet.glb")


# ==============================================================================
# (C) ソラリスの街 豪華3D建築＆自然モデル (12種)
# 建物の正面玄関は Blender +Y (= Godot -Z) 向き
# ==============================================================================

def build_astral_tree():
    clear_scene()
    m_bark = make_mat("AstralBark", (0.50, 0.36, 0.24, 1.0), roughness=0.88)
    m_gold_leaf = make_mat("AstralGoldLeaf", (0.98, 0.85, 0.40, 1.0), roughness=0.58, emission=(0.55, 0.42, 0.10), emission_strength=0.9)
    m_pink_leaf = make_mat("AstralPinkLeaf", (1.0, 0.72, 0.82, 1.0), roughness=0.60, emission=(0.45, 0.22, 0.30), emission_strength=0.8)
    m_peach_leaf = make_mat("AstralPeachLeaf", (1.0, 0.82, 0.62, 1.0), roughness=0.58, emission=(0.50, 0.32, 0.14), emission_strength=0.85)
    m_orb = make_mat("StarOrb", (1.0, 0.96, 0.68, 1.0), roughness=0.1, emission=(1.0, 0.92, 0.52), emission_strength=3.0)

    # 根が張った力強い太幹
    trunk_pts = [(0, 0, 0.0), (0, 0.08, 1.5), (0.05, -0.05, 3.0), (0, 0, 4.4)]
    trunk_r = [1.15, 0.78, 0.64, 0.48]
    create_tube_along_points("AstralTrunk", trunk_pts, trunk_r, 12, m_bark)

    # 地面へ広がる6本の大根
    for i in range(6):
        ang = (i / 6.0) * math.tau
        r_pts = [
            (math.cos(ang) * 0.65, math.sin(ang) * 0.65, 1.1),
            (math.cos(ang) * 1.35, math.sin(ang) * 1.35, 0.45),
            (math.cos(ang) * 1.95, math.sin(ang) * 1.95, 0.0),
        ]
        create_tube_along_points(f"Root_{i}", r_pts, [0.36, 0.24, 0.10], 8, m_bark)

    # 四方へ伸びる大枝
    branches = [
        (0.0, 0.0, 3.8, -1.8, 0.4, 5.2),
        (0.0, 0.0, 3.9, 1.9, -0.3, 5.3),
        (0.0, 0.0, 4.0, 0.2, 1.7, 5.2),
        (0.0, 0.0, 4.0, -0.3, -1.6, 5.1),
    ]
    for idx, (x0, y0, z0, x1, y1, z1) in enumerate(branches):
        create_tube_along_points(f"Branch_{idx}", [(x0, y0, z0), ((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5 + 0.3), (x1, y1, z1)], [0.32, 0.22, 0.14], 8, m_bark)

    # 黄金×桃色×桜色の豪華多層樹冠（キービジュアル中央の大樹を再現！）
    canopies = [
        (0.0, 0.0, 6.1, 2.35, 1.55, m_peach_leaf),
        (-1.8, 0.3, 5.4, 1.85, 1.35, m_gold_leaf),
        (1.85, -0.2, 5.5, 1.90, 1.38, m_pink_leaf),
        (0.2, 1.55, 5.3, 1.65, 1.20, m_gold_leaf),
        (-0.2, -1.55, 5.3, 1.68, 1.22, m_pink_leaf),
        (-1.1, -0.9, 6.4, 1.45, 1.05, m_gold_leaf),
        (1.1, 0.9, 6.4, 1.48, 1.08, m_pink_leaf),
    ]
    for x, y, z, rx, rz, mat in canopies:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=rx, location=(x, y, z))
        lf = bpy.context.active_object
        lf.scale = (1.0, 0.96, rz / rx)
        assign_mat(lf, mat)

    # 周囲に舞う星光の粒オーブ
    orb_coords = [
        (-2.6, 1.2, 4.6), (2.7, 1.0, 4.8), (0.0, 2.5, 5.8),
        (-1.4, -2.3, 5.1), (1.9, -2.0, 4.5), (-0.8, 0.5, 7.6), (1.2, -0.4, 7.4)
    ]
    for ox, oy, oz in orb_coords:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14, location=(ox, oy, oz))
        assign_mat(bpy.context.active_object, m_orb, smooth=False)

    export_glb("env_astral_tree.glb")


def build_fountain():
    clear_scene()
    m_marble = make_mat("FountainMarble", (0.88, 0.87, 0.84, 1.0), roughness=0.45)
    m_trim = make_mat("FountainTrim", (0.76, 0.75, 0.72, 1.0), roughness=0.55)
    m_water = make_mat("FountainWater", (0.20, 0.70, 0.96, 0.78), roughness=0.08, emission=(0.08, 0.35, 0.55), emission_strength=0.9)
    m_spray = make_mat("FountainSpray", (0.85, 0.96, 1.0, 0.82), roughness=0.12, emission=(0.65, 0.88, 1.0), emission_strength=1.2)

    # 八角形の白大理石水盤
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=1.95, depth=0.48, location=(0, 0, 0.24))
    assign_mat(bpy.context.active_object, m_marble, smooth=False)
    bpy.ops.mesh.primitive_torus_add(major_radius=1.82, minor_radius=0.14, location=(0, 0, 0.50))
    assign_mat(bpy.context.active_object, m_trim)

    # 青く輝く水面
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.74, depth=0.12, location=(0, 0, 0.44))
    assign_mat(bpy.context.active_object, m_water)

    # 中央2段の石柱＆水盤
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.34, depth=0.95, location=(0, 0, 0.88))
    assign_mat(bpy.context.active_object, m_marble)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.88, depth=0.16, location=(0, 0, 1.32))
    assign_mat(bpy.context.active_object, m_marble)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.78, depth=0.08, location=(0, 0, 1.40))
    assign_mat(bpy.context.active_object, m_water)

    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.18, depth=0.65, location=(0, 0, 1.72))
    assign_mat(bpy.context.active_object, m_marble)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.44, depth=0.12, location=(0, 0, 2.02))
    assign_mat(bpy.context.active_object, m_marble)

    # 噴き上がる水の柱＆しぶき
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=0.16, radius2=0.05, depth=0.62, location=(0, 0, 2.38))
    assign_mat(bpy.context.active_object, m_spray)

    export_glb("env_fountain.glb")


def build_cottage(filename, roof_rgba):
    clear_scene()
    m_wall = make_mat("WallCream", (0.94, 0.89, 0.78, 1.0), roughness=0.85)
    m_beam = make_mat("WoodBeam", (0.44, 0.28, 0.16, 1.0), roughness=0.82)
    m_roof = make_mat("CottageRoof", roof_rgba, roughness=0.72)
    m_stone = make_mat("ChimneyStone", (0.52, 0.50, 0.48, 1.0), roughness=0.90)
    m_win = make_mat("WarmWindow", (1.0, 0.86, 0.48, 1.0), roughness=0.25, emission=(1.0, 0.78, 0.35), emission_strength=1.4)
    m_door = make_mat("WoodDoor", (0.52, 0.32, 0.15, 1.0), roughness=0.78)

    # 石基礎
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.18))
    base = bpy.context.active_object
    base.scale = (2.15, 1.75, 0.18)
    assign_mat(base, m_stone, smooth=False)

    # 本体壁
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.56))
    wall = bpy.context.active_object
    wall.scale = (2.0, 1.6, 1.25)
    assign_mat(wall, m_wall, smooth=False)

    # ハーフティンバー木枠柱（四隅）
    for sx in [-1.98, 1.98]:
        for sy in [-1.58, 1.58]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 1.56))
            col = bpy.context.active_object
            col.scale = (0.12, 0.12, 1.28)
            assign_mat(col, m_beam, smooth=False)

    # 切妻三角屋根
    mesh = bpy.data.meshes.new("GableRoof")
    bm = bmesh.new()
    rx, ry, z_eave, z_peak = 2.45, 2.05, 2.65, 4.45
    v1 = bm.verts.new((-rx, -ry, z_eave))
    v2 = bm.verts.new((rx, -ry, z_eave))
    v3 = bm.verts.new((rx, ry, z_eave))
    v4 = bm.verts.new((-rx, ry, z_eave))
    vp1 = bm.verts.new((-rx, 0.0, z_peak))
    vp2 = bm.verts.new((rx, 0.0, z_peak))
    bm.faces.new((v1, v2, vp2, vp1))
    bm.faces.new((v3, v4, vp1, vp2))
    bm.faces.new((v4, v1, vp1))
    bm.faces.new((v2, v3, vp2))
    bm.faces.new((v1, v4, v3, v2))
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    rf = bpy.data.objects.new("RoofObj", mesh)
    bpy.context.collection.objects.link(rf)
    assign_mat(rf, m_roof, smooth=False)

    # 石煙突
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(1.15, -0.75, 4.05))
    ch = bpy.context.active_object
    ch.scale = (0.34, 0.34, 0.85)
    assign_mat(ch, m_stone, smooth=False)

    # 正面 (+Y) の木ドア＆暖色発光窓×2
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.62, 1.0))
    dr = bpy.context.active_object
    dr.scale = (0.48, 0.08, 0.72)
    assign_mat(dr, m_door, smooth=False)
    for sx in [-1.05, 1.05]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 1.63, 1.65))
        wn = bpy.context.active_object
        wn.scale = (0.42, 0.06, 0.42)
        assign_mat(wn, m_win, smooth=False)

    export_glb(filename)


def build_windmill():
    clear_scene()
    m_stone = make_mat("WmStone", (0.76, 0.73, 0.67, 1.0), roughness=0.88)
    m_roof = make_mat("WmRoofBlue", (0.22, 0.42, 0.74, 1.0), roughness=0.68)
    m_wood = make_mat("WmWood", (0.48, 0.30, 0.16, 1.0), roughness=0.80)
    m_sail = make_mat("WmSail", (0.96, 0.92, 0.82, 1.0), roughness=0.75)

    # テーパー石塔
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=1.95, radius2=1.28, depth=5.2, location=(0, 0, 2.6))
    assign_mat(bpy.context.active_object, m_stone)
    # 青いドーム屋根
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=1.48, radius2=0.10, depth=2.1, location=(0, 0, 6.2))
    assign_mat(bpy.context.active_object, m_roof)

    # 正面 (+Y) の巨大な木製4枚風車羽根
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.22, depth=0.65, location=(0, 1.48, 4.35))
    hub = bpy.context.active_object
    hub.rotation_euler = (math.pi / 2.0, 0, 0)
    assign_mat(hub, m_wood)

    for k in range(4):
        ang = k * (math.pi / 2.0) + 0.45
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(math.cos(ang) * 1.65, 1.78, 4.35 + math.sin(ang) * 1.65))
        arm = bpy.context.active_object
        arm.scale = (1.65, 0.06, 0.09)
        arm.rotation_euler = (0.0, -ang, 0.0)
        assign_mat(arm, m_wood, smooth=False)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(math.cos(ang) * 2.05 - math.sin(ang) * 0.28, 1.80, 4.35 + math.sin(ang) * 2.05 + math.cos(ang) * 0.28))
        sail = bpy.context.active_object
        sail.scale = (1.20, 0.04, 0.28)
        sail.rotation_euler = (0.0, -ang, 0.0)
        assign_mat(sail, m_sail, smooth=False)

    export_glb("env_windmill.glb")


def build_stall():
    clear_scene()
    m_wood = make_mat("StallWood", (0.56, 0.37, 0.20, 1.0), roughness=0.82)
    m_red = make_mat("StallRed", (0.86, 0.24, 0.20, 1.0), roughness=0.70)
    m_white = make_mat("StallWhite", (0.97, 0.94, 0.88, 1.0), roughness=0.72)
    m_apple = make_mat("StallApple", (0.92, 0.22, 0.16, 1.0), roughness=0.35)
    m_pot = make_mat("StallPotion", (0.28, 0.85, 1.0, 0.9), roughness=0.15, emission=(0.15, 0.65, 0.95), emission_strength=1.2)
    m_bread = make_mat("StallBread", (0.88, 0.62, 0.28, 1.0), roughness=0.78)

    # カウンター台
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.48))
    cnt = bpy.context.active_object
    cnt.scale = (1.25, 0.62, 0.48)
    assign_mat(cnt, m_wood, smooth=False)

    # 支柱4本
    for sx in [-1.15, 1.15]:
        for sy in [-0.52, 0.52]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.065, depth=2.15, location=(sx, sy, 1.08))
            assign_mat(bpy.context.active_object, m_wood)

    # 赤白ストライプ日よけテント屋根（5枚パネル）
    for i in range(5):
        x = -1.04 + i * 0.52
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, 0.02, 2.22))
        seg = bpy.context.active_object
        seg.scale = (0.26, 0.82, 0.08)
        seg.rotation_euler = (-0.22, 0.0, 0.0)
        assign_mat(seg, m_red if i % 2 == 0 else m_white, smooth=False)

    # 陳列アイテム（リンゴ・パン・青いポーション瓶）
    for ax in [-0.72, -0.52]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.11, location=(ax, 0.15, 1.06))
        assign_mat(bpy.context.active_object, m_apple)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.15, location=(0.0, 0.12, 1.06))
    br = bpy.context.active_object
    br.scale = (1.4, 0.9, 0.65)
    assign_mat(br, m_bread)
    for px in [0.58, 0.78]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.075, depth=0.22, location=(px, 0.12, 1.08))
        assign_mat(bpy.context.active_object, m_pot)

    export_glb("env_stall.glb")


def build_shrine():
    clear_scene()
    m_stone = make_mat("ShrineStone", (0.58, 0.56, 0.54, 1.0), roughness=0.90)
    m_vermilion = make_mat("ShrineRed", (0.86, 0.18, 0.14, 1.0), roughness=0.52)
    m_wall = make_mat("ShrineWhite", (0.95, 0.93, 0.88, 1.0), roughness=0.80)
    m_tile = make_mat("ShrineTile", (0.20, 0.22, 0.28, 1.0), roughness=0.58)
    m_lantern = make_mat("LanternGlow", (1.0, 0.82, 0.40, 1.0), roughness=0.35, emission=(1.0, 0.68, 0.22), emission_strength=2.0)

    # 石壇
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.25))
    st = bpy.context.active_object
    st.scale = (2.6, 2.2, 0.25)
    assign_mat(st, m_stone, smooth=False)

    # 白壁本体＆朱色柱
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.65))
    wl = bpy.context.active_object
    wl.scale = (2.1, 1.7, 1.2)
    assign_mat(wl, m_wall, smooth=False)

    for sx in [-2.12, -0.75, 0.75, 2.12]:
        for sy in [-1.72, 1.72]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.14, depth=2.5, location=(sx, sy, 1.65))
            assign_mat(bpy.context.active_object, m_vermilion)

    # 二重の反り黒瓦屋根
    for z, w, d, h in [(3.10, 3.15, 2.65, 1.25), (4.25, 2.25, 1.85, 1.10)]:
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=w, radius2=0.45, depth=h, location=(0, 0, z))
        rf = bpy.context.active_object
        rf.rotation_euler = (0, 0, math.pi / 4.0)
        rf.scale = (1.0, d / w, 1.0)
        assign_mat(rf, m_tile, smooth=False)

    # 正面 (+Y) 提灯×2
    for sx in [-1.15, 1.15]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.22, location=(sx, 2.02, 2.25))
        ln = bpy.context.active_object
        ln.scale = (0.85, 0.85, 1.25)
        assign_mat(ln, m_lantern)

    export_glb("env_shrine.glb")


def build_torii():
    clear_scene()
    m_red = make_mat("ToriiRed", (0.88, 0.18, 0.14, 1.0), roughness=0.48)
    m_dark = make_mat("ToriiDark", (0.14, 0.13, 0.15, 1.0), roughness=0.55)

    for sx in [-1.35, 1.35]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.19, depth=3.6, location=(sx, 0, 1.8))
        assign_mat(bpy.context.active_object, m_red)
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.24, depth=0.45, location=(sx, 0, 0.22))
        assign_mat(bpy.context.active_object, m_dark)

    # 貫（ぬき）
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 2.85))
    nuki = bpy.context.active_object
    nuki.scale = (1.95, 0.14, 0.14)
    assign_mat(nuki, m_red, smooth=False)

    # 額束（がくづか）
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 3.22))
    gk = bpy.context.active_object
    gk.scale = (0.28, 0.16, 0.26)
    assign_mat(gk, m_dark, smooth=False)

    # 反り笠木（かさぎ）
    pts = [(-2.35, 0, 3.82), (-1.2, 0, 3.60), (0, 0, 3.55), (1.2, 0, 3.60), (2.35, 0, 3.82)]
    create_tube_along_points("ToriiKasagi", pts, [0.16, 0.18, 0.19, 0.18, 0.16], 8, m_dark, smooth=False)
    pts2 = [(-2.15, 0, 3.64), (-1.1, 0, 3.45), (0, 0, 3.42), (1.1, 0, 3.45), (2.15, 0, 3.64)]
    create_tube_along_points("ToriiShimagi", pts2, [0.13, 0.14, 0.14, 0.14, 0.13], 8, m_red, smooth=False)

    export_glb("env_torii.glb")


def build_bridge():
    clear_scene()
    m_red = make_mat("BridgeRed", (0.86, 0.20, 0.15, 1.0), roughness=0.52)
    m_wood = make_mat("BridgeWood", (0.52, 0.34, 0.18, 1.0), roughness=0.82)
    m_gold = make_mat("BridgeGold", (0.96, 0.78, 0.24, 1.0), roughness=0.25, metallic=0.85)

    segs = 9
    for i in range(segs):
        t = (i / (segs - 1)) * 2.0 - 1.0
        x = t * 2.15
        z = (1.0 - t * t) * 0.85 + 0.08
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, 0, z))
        plank = bpy.context.active_object
        plank.scale = (0.30, 1.05, 0.08)
        plank.rotation_euler = (0.0, 0.42 * t, 0.0)
        assign_mat(plank, m_wood, smooth=False)

    # 両側の朱色アーチ欄干＆金色擬宝珠
    for sy in [-1.02, 1.02]:
        rail_pts = [(((i / 8.0) * 2.0 - 1.0) * 2.15, sy, (1.0 - ((i / 8.0) * 2.0 - 1.0) ** 2) * 0.85 + 0.72) for i in range(9)]
        create_tube_along_points(f"Rail_{sy}", rail_pts, [0.075] * 9, 8, m_red)
        for t in [-1.0, -0.5, 0.0, 0.5, 1.0]:
            x = t * 2.15
            z = (1.0 - t * t) * 0.85 + 0.42
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.075, depth=0.68, location=(x, sy, z))
            assign_mat(bpy.context.active_object, m_red)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.095, location=(x, sy, z + 0.40))
            assign_mat(bpy.context.active_object, m_gold)

    export_glb("env_bridge.glb")


def build_nature_tree(filename, leaf_main, leaf_sub):
    clear_scene()
    m_bark = make_mat("TreeBark", (0.46, 0.30, 0.17, 1.0), roughness=0.90)
    m_l1 = make_mat("TreeLeaf1", leaf_main, roughness=0.70)
    m_l2 = make_mat("TreeLeaf2", leaf_sub, roughness=0.72)

    create_tube_along_points("Trunk", [(0, 0, 0), (0.06, -0.04, 1.2), (0, 0, 2.3)], [0.36, 0.25, 0.18], 8, m_bark)
    blobs = [
        (0.0, 0.0, 2.85, 1.15, 0.95, m_l1),
        (-0.82, 0.32, 2.45, 0.82, 0.72, m_l2),
        (0.84, -0.25, 2.52, 0.86, 0.74, m_l1),
        (0.15, 0.76, 2.48, 0.78, 0.68, m_l2),
        (-0.18, -0.72, 2.42, 0.75, 0.66, m_l1),
    ]
    for x, y, z, rx, rz, mat in blobs:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=10, radius=rx, location=(x, y, z))
        lf = bpy.context.active_object
        lf.scale = (1.0, 1.0, rz / rx)
        assign_mat(lf, mat)

    export_glb(filename)


def build_boat():
    clear_scene()
    m_wood = make_mat("BoatWood", (0.56, 0.36, 0.18, 1.0), roughness=0.80)
    m_dark = make_mat("BoatDark", (0.38, 0.24, 0.12, 1.0), roughness=0.85)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=1.0, location=(0, 0, 0.24))
    hull = bpy.context.active_object
    for v in hull.data.vertices:
        if v.co.z > 0.05:
            v.co.z = 0.05
    hull.scale = (0.62, 1.35, 0.35)
    assign_mat(hull, m_wood)

    # 座席板×2
    for sy in [-0.35, 0.35]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, sy, 0.22))
        seat = bpy.context.active_object
        seat.scale = (0.52, 0.14, 0.04)
        assign_mat(seat, m_dark, smooth=False)

    # オール
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.025, depth=1.15, location=(0.56, -0.05, 0.30))
    oar = bpy.context.active_object
    oar.rotation_euler = (1.35, 0.25, 0.35)
    assign_mat(oar, m_dark)

    export_glb("env_boat.glb")


if __name__ == "__main__":
    # (A) 武器・道具12種
    build_flame_blade()
    build_bow()
    build_scepter()
    build_dagger()
    build_grimoire()
    build_hammer()
    build_flask()
    build_fan()
    build_rifle()
    build_pan()
    build_rod()
    build_pickaxe()
    # (B) 頭装備・帽子7種
    build_hat_ranger()
    build_hat_paladin_helm()
    build_hat_chef()
    build_hat_straw()
    build_hat_goggles()
    build_hat_eboshi()
    build_hat_circlet()
    # (C) 街建築・自然12種
    build_astral_tree()
    build_fountain()
    build_cottage("env_house_west.glb", (0.80, 0.26, 0.20, 1.0))
    build_cottage("env_house_blue.glb", (0.22, 0.44, 0.78, 1.0))
    build_windmill()
    build_stall()
    build_shrine()
    build_torii()
    build_bridge()
    build_nature_tree("env_tree_sakura.glb", (1.0, 0.72, 0.84, 1.0), (1.0, 0.84, 0.90, 1.0))
    build_nature_tree("env_tree_oak.glb", (0.22, 0.58, 0.24, 1.0), (0.34, 0.68, 0.28, 1.0))
    build_boat()
    print("=== ALL 31 EXTENDED 3D GLB MODELS GENERATED SUCCESSFULLY ===")
