"""ソラリスの街（建物・自然・小物）の3Dモデルを生成する。

実行: blender --background --python assets-work/build_town_assets.py
座標系: Blender +Z = Godot +Y(上), Blender +Y = Godot -Z(建物の正面)

- 色は sRGB（画面で見える色）で指定し、書き出し時にリニア値へ変換する
- 1モデル = 1メッシュにまとめ、描画回数を素材の数までに抑える
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "game", "assets", "models"))


def hex_rgb(value):
    return tuple(int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


class Builder:
    """素材ごとに面を積み上げ、最後に1つのメッシュとして書き出す"""

    def __init__(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.bm = bmesh.new()
        self.mats = []
        self.index = {}
        self.objects = []

    def mat(self, name, color, rough=0.8, metal=0.0, glow=0.0):
        if name in self.index:
            return self.index[name]
        rgb = [to_linear(c) for c in hex_rgb(color)]
        m = bpy.data.materials.new(name)
        if m.node_tree is None:
            m.use_nodes = True
        node = m.node_tree.nodes.get("Principled BSDF")
        node.inputs["Base Color"].default_value = (*rgb, 1.0)
        node.inputs["Roughness"].default_value = rough
        node.inputs["Metallic"].default_value = metal
        if glow > 0.0:
            node.inputs["Emission Color"].default_value = (*rgb, 1.0)
            node.inputs["Emission Strength"].default_value = glow
        self.mats.append(m)
        self.index[name] = len(self.mats) - 1
        return self.index[name]

    def _finish(self, verts, mat, smooth):
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = mat
            f.smooth = smooth
        return verts

    def box(self, loc, half, mat, rot=(0, 0, 0), bevel=0.03):
        """half は中心から端までの長さ（全長の半分）"""
        m = Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*half, 1.0))
        verts = bmesh.ops.create_cube(self.bm, size=2.0, matrix=m)["verts"]
        if bevel > 0.0:
            edges = list({e for v in verts for e in v.link_edges})
            res = bmesh.ops.bevel(self.bm, geom=edges, offset=min(bevel, min(half) * 0.6), segments=1, affect="EDGES")
            verts = list({v for f in res["faces"] for v in f.verts} | {v for v in verts if v.is_valid})
        return self._finish(verts, mat, False)

    def cyl(self, loc, r1, r2, depth, mat, seg=12, rot=(0, 0, 0), smooth=True):
        m = Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4()
        verts = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=seg, radius1=r1, radius2=max(r2, 0.001), depth=depth, matrix=m)["verts"]
        self._finish(verts, mat, smooth)
        for f in {f for v in verts for f in v.link_faces}:
            if len(f.verts) > 4:
                f.smooth = False
        return verts

    def ball(self, loc, radius, mat, detail=2, lump=0.0, freq=1.6, smooth=True, seed=0.0):
        """radius は数値か (x, y, z)。lump で表面に凹凸を付ける"""
        r = Vector((radius,) * 3 if isinstance(radius, (int, float)) else radius)
        verts = bmesh.ops.create_icosphere(self.bm, subdivisions=detail, radius=1.0)["verts"]
        off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
        for v in verts:
            n = v.co.normalized()
            k = 1.0 + lump * noise.noise(n * freq + off)
            v.co = Vector(loc) + Vector((n.x * r.x, n.y * r.y, n.z * r.z)) * k
        return self._finish(verts, mat, smooth)

    def tube(self, points, radii, mat, sides=8, smooth=True):
        pts = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            u = t.cross(ref).normalized()
            w = t.cross(u)
            rings.append([self.bm.verts.new(p + (u * math.cos(a) + w * math.sin(a)) * radii[i])
                          for a in (math.tau * s / sides for s in range(sides))])
        for a, b in zip(rings, rings[1:]):
            for s in range(sides):
                self.bm.faces.new((a[s], a[(s + 1) % sides], b[(s + 1) % sides], b[s]))
        self.bm.faces.new(rings[0])
        self.bm.faces.new(rings[-1])
        return self._finish([v for r in rings for v in r], mat, smooth)

    def poly(self, points, mat, smooth=False):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in points])
        f.material_index = mat
        f.smooth = smooth
        return f

    def leaves(self, center, radius, mat, count, size, rng):
        """葉の束の表面に小さな葉を散らして、輪郭をふさふさに見せる"""
        c = Vector(center)
        r = Vector((radius,) * 3 if isinstance(radius, (int, float)) else radius)
        for _ in range(count):
            z = rng.uniform(-0.55, 1.0)
            a = rng.uniform(0, math.tau)
            h = math.sqrt(max(0.0, 1 - z * z))
            n = Vector((h * math.cos(a), h * math.sin(a), z))
            p = c + Vector((n.x * r.x, n.y * r.y, n.z * r.z)) * rng.uniform(0.98, 1.08)
            side = n.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
            up = (n.cross(side) + n * rng.uniform(0.1, 0.7)).normalized()
            s = size * rng.uniform(0.7, 1.3)
            pts = [p - up * s, p + side * s * 0.55, p + up * s, p - side * s * 0.55]
            self.poly(pts, mat)
            self.poly(list(reversed(pts)), mat)

    def flush(self, name, origin=(0, 0, 0), fix_normals=True):
        """ここまでの面を1つのオブジェクトにする（動く部品を分けたいときに使う）"""
        if fix_normals:
            solid = [f for f in self.bm.faces if any(len(e.link_faces) > 1 for e in f.edges)]
            bmesh.ops.recalc_face_normals(self.bm, faces=solid)
        o = Vector(origin)
        for v in self.bm.verts:
            v.co -= o
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.mats:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = o
        bpy.context.collection.objects.link(obj)
        self.bm = bmesh.new()

    def export(self, filename):
        if self.bm.faces:
            self.flush(filename.removesuffix(".glb"))
        path = os.path.join(OUT_DIR, filename)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True)
        print("[Exported]", filename)


# ---------------------------------------------------------------- 木・茂み

def canopy(b, blobs, leaf_size, per_blob, rng, lump=0.35, detail=3):
    for i, (x, y, z, rx, rz, mat, leaf_mat) in enumerate(blobs):
        b.ball((x, y, z), (rx, rx, rz), mat, detail=detail, lump=lump, freq=2.4, seed=i + 1)
        b.leaves((x, y, z), (rx, rx, rz), leaf_mat, int(per_blob * rx * rx), leaf_size, rng)


def build_astral_tree():
    b = Builder()
    rng = random.Random(3)
    bark = b.mat("AstralBark", "A97C54", 0.9)
    bark_hi = b.mat("AstralBarkLight", "C79C66", 0.85)
    gold = b.mat("AstralGold", "F2B93C", 0.7, glow=0.10)
    gold_hi = b.mat("AstralGoldLight", "FFD96B", 0.7, glow=0.18)
    pink = b.mat("AstralPink", "EE8FAE", 0.7, glow=0.08)
    pink_hi = b.mat("AstralPinkLight", "FFBCD0", 0.7, glow=0.14)
    orb = b.mat("AstralOrb", "FFF0A8", 0.2, glow=2.5)

    b.tube([(0, 0, -0.1), (0.05, 0.05, 0.7), (-0.06, 0.1, 1.7), (0.06, -0.04, 3.0), (0, 0, 4.5)],
           [1.35, 0.98, 0.76, 0.66, 0.5], bark, 14)
    for i in range(9):
        a = math.tau * i / 9 + 0.2
        r = 1.0 + 0.25 * (i % 3)
        ca, sa = math.cos(a), math.sin(a)
        b.tube([(ca * 0.55, sa * 0.55, 1.5), (ca * 1.05, sa * 1.05, 0.62),
                (math.cos(a + 0.15) * 1.6 * r, math.sin(a + 0.15) * 1.6 * r, 0.16),
                (math.cos(a + 0.3) * 2.2 * r, math.sin(a + 0.3) * 2.2 * r, -0.08)],
               [0.34, 0.34, 0.2, 0.06], bark if i % 2 else bark_hi, 8)
    for i in range(6):
        a = math.tau * i / 6 + 0.4
        ca, sa = math.cos(a), math.sin(a)
        b.tube([(0, 0, 3.3), (ca * 0.9, sa * 0.9, 4.3), (ca * 2.2, sa * 2.2, 5.1)], [0.4, 0.28, 0.12], bark, 8)

    b.flush("Trunk")  # 葉と幹を分け、ゲーム側で別々に透けさせる
    blobs = [(0, 0, 7.0, 1.9, 1.35, gold, gold_hi)]
    for i in range(6):
        a = math.tau * i / 6 + 0.1
        g = i % 3 != 2
        blobs.append((math.cos(a) * 1.55, math.sin(a) * 1.55, 6.35, 1.4, 1.05, gold if g else pink, gold_hi if g else pink_hi))
    for i in range(9):
        a = math.tau * i / 9
        g = i % 3 == 0
        rr = 2.75 + 0.2 * (i % 2)
        blobs.append((math.cos(a) * rr, math.sin(a) * rr, 5.35 + 0.18 * (i % 3), 1.2, 0.92, gold if g else pink, gold_hi if g else pink_hi))
    canopy(b, blobs, 0.15, 75, rng)
    for i in range(12):
        a = math.tau * i / 12
        b.ball((math.cos(a) * rng.uniform(2.4, 3.7), math.sin(a) * rng.uniform(2.4, 3.7), rng.uniform(3.8, 4.7)), 0.09, orb, 1)
    b.flush("Canopy")
    b.export("env_astral_tree.glb")


def build_tree(filename, dark, light, seed, bark_hex="7A5535"):
    b = Builder()
    rng = random.Random(seed)
    bark = b.mat("Bark", bark_hex, 0.92)
    d = b.mat("LeafDark", dark, 0.8)
    l = b.mat("LeafLight", light, 0.8)
    b.tube([(0, 0, -0.05), (0.03, -0.02, 0.35), (0.08, -0.05, 1.2), (0, 0, 2.3)], [0.44, 0.28, 0.21, 0.15], bark, 9)
    for i in range(5):
        a = math.tau * i / 5
        b.tube([(math.cos(a) * 0.15, math.sin(a) * 0.15, 0.35), (math.cos(a) * 0.55, math.sin(a) * 0.55, -0.04)], [0.13, 0.05], bark, 6)
    for a in (0.3, 2.4, 4.5):
        b.tube([(0, 0, 1.5), (math.cos(a) * 0.8, math.sin(a) * 0.8, 2.4)], [0.12, 0.06], bark, 6)
    blobs = [(0.0, 0.0, 3.25, 0.95, 0.75, l, l)]
    for i in range(6):
        a = math.tau * i / 6 + seed
        blobs.append((math.cos(a) * 0.88, math.sin(a) * 0.88, 2.6 + 0.16 * (i % 2), 0.76, 0.62, l if i % 2 else d, l))
    canopy(b, blobs, 0.105, 105, rng, detail=2)
    b.export(filename)


def build_pine():
    b = Builder()
    rng = random.Random(11)
    bark = b.mat("Bark", "6B4A30", 0.92)
    d = b.mat("PineDark", "3C7D45", 0.85)
    l = b.mat("PineLight", "5E9F52", 0.85)
    b.cyl((0, 0, 0.5), 0.22, 0.15, 1.1, bark, 8)
    for i, (z, r, h) in enumerate([(1.35, 1.2, 1.25), (2.1, 0.95, 1.15), (2.8, 0.68, 1.05), (3.45, 0.42, 0.9)]):
        verts = b.cyl((0, 0, z), r, 0.04, h, d if i % 2 == 0 else l, 11, rot=(0, 0, i * 0.5), smooth=False)
        for v in verts:
            if v.co.z < z:
                v.co.x *= rng.uniform(0.86, 1.12)
                v.co.y *= rng.uniform(0.86, 1.12)
                v.co.z -= rng.uniform(0.0, 0.16)
    b.export("env_pine.glb")


def build_bush(filename, flower=None):
    b = Builder()
    rng = random.Random(5)
    d = b.mat("BushDark", "4B8C3C", 0.85)
    l = b.mat("BushLight", "76B44C", 0.85)
    blobs = [(0, 0, 0.36, 0.5, 0.42, d, l), (0.46, 0.1, 0.27, 0.36, 0.32, l, l), (-0.42, -0.08, 0.28, 0.38, 0.33, d, l), (0.05, -0.34, 0.24, 0.33, 0.28, l, l)]
    canopy(b, blobs, 0.075, 190, rng, detail=2)
    if flower:
        f = b.mat("BushFlower", flower, 0.6)
        c = b.mat("FlowerCenter", "FFE27A", 0.6)
        for x, y, z, rx, rz, *_ in blobs:
            for _ in range(5):
                a, e = rng.uniform(0, math.tau), rng.uniform(0.3, 1.3)
                p = (x + math.cos(a) * math.cos(e) * rx * 1.05, y + math.sin(a) * math.cos(e) * rx * 1.05, z + math.sin(e) * rz * 1.08)
                b.ball(p, (0.075, 0.075, 0.05), f, 1)
                b.ball((p[0], p[1], p[2] + 0.035), 0.028, c, 1)
    b.export(filename)


# ---------------------------------------------------------------- 西側の建物

def roof_slope(b, hx, hy, z_eave, z_peak, mats, rows=8, tiles=13):
    """瓦を1枚ずつずらして重ねた切妻屋根"""
    rise, run = z_peak - z_eave, hy
    ang = math.atan2(rise, run)
    length = math.hypot(rise, run)
    for side in (-1, 1):
        for r in range(rows):
            t = (r + 0.5) / rows
            y, z = side * run * (1 - t), z_eave + rise * t
            shift = 0.5 if r % 2 else 0.0
            for i in range(tiles + (1 if shift else 0)):
                x = -hx + (i + 0.5 - shift) * 2 * hx / tiles
                w = hx / tiles
                left, right = max(-hx, x - w), min(hx, x + w)
                if right - left < 0.05:
                    continue
                b.box(((left + right) / 2, y, z + 0.05), ((right - left) / 2 - 0.012, length / rows * 0.62, 0.045),
                      mats[(i * 7 + r * 3 + (i * r) % 5) % len(mats)], rot=(-side * (ang - 0.09), 0, 0), bevel=0.02)


def build_cottage(filename, roof_hex):
    b = Builder()
    wall = b.mat("Wall", "F1E2C2", 0.9)
    beam = b.mat("Beam", "754B2C", 0.85)
    stone = b.mat("Stone", "A79F92", 0.95)
    stone_d = b.mat("StoneDark", "857D72", 0.95)
    glass = b.mat("Window", "FFDC8A", 0.3, glow=0.7)
    door = b.mat("Door", "8E5A30", 0.8)
    leaf = b.mat("BoxLeaf", "5C9C45", 0.85)
    flower = b.mat("BoxFlower", "F2718B", 0.7)
    metal = b.mat("Brass", "D9A441", 0.35, 0.6)
    roofs = [b.mat(f"Roof{i}", h, 0.75) for i, h in enumerate(roof_hex)]

    b.box((0, 0, 0.2), (2.15, 1.75, 0.22), stone, bevel=0.05)
    for i in range(9):
        b.box((-1.95 + i * 0.49, 1.72, 0.2 + 0.05 * (i % 2)), (0.21, 0.09, 0.13), stone_d if i % 2 else stone, bevel=0.03)
    b.box((0, 0, 1.56), (2.0, 1.6, 1.25), wall, bevel=0)
    peak, eave = 4.45, 2.6
    for sx in (-1, 1):
        x = sx * 2.0
        b.poly([(x, -1.6, 2.78), (x, 1.6, 2.78), (x, 0, 4.25)], wall)
        b.poly([(x, 0, 4.25), (x, 1.6, 2.78), (x, -1.6, 2.78)], wall)
        b.box((x, 0, 2.78), (0.07, 1.66, 0.09), beam)
        b.box((x, 0, 3.45), (0.07, 0.07, 0.66), beam)
        b.box((x, 0, 1.56), (0.06, 0.08, 1.2), beam)
        for s in (-1, 1):
            b.box((x, s * 0.8, 1.56), (0.055, 0.07, 0.98), beam, rot=(s * 0.62, 0, 0))
        b.box((x * 1.03, 0, 3.3), (0.05, 0.3, 0.3), beam)
        b.box((x * 1.05, 0, 3.3), (0.05, 0.22, 0.22), glass, bevel=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * 1.98, sy * 1.58, 1.56), (0.12, 0.12, 1.27), beam)
    for sy in (-1, 1):
        b.box((0, sy * 1.6, 2.72), (2.05, 0.08, 0.1), beam)
        b.box((0, sy * 1.6, 0.5), (2.05, 0.07, 0.08), beam)
        for sx in (-1, 1):
            b.box((sx * 0.56, sy * 1.6, 1.56), (0.07, 0.07, 1.2), beam)
    roof_slope(b, 2.45, 2.1, eave, peak, roofs)
    b.box((0, 0, peak + 0.06), (2.5, 0.12, 0.09), beam)
    for sx in (-1, 1):
        for sy in (-1, 1):
            ang = math.atan2(peak - eave, 2.1)
            b.box((sx * 2.42, sy * 1.05, (peak + eave) / 2 - 0.05), (0.06, 1.42, 0.1), beam, rot=(-sy * ang, 0, 0))

    b.box((1.2, -0.75, 4.1), (0.34, 0.34, 0.85), stone)
    b.box((1.2, -0.75, 4.95), (0.42, 0.42, 0.1), stone_d)
    # 玄関
    b.box((0, 1.63, 1.12), (0.5, 0.06, 0.78), beam)
    b.box((0, 1.68, 1.08), (0.4, 0.06, 0.7), door)
    for dx in (-0.14, 0.14):
        b.box((dx, 1.745, 1.08), (0.012, 0.01, 0.66), beam, bevel=0)
    b.ball((0.27, 1.77, 1.05), 0.05, metal, 1)
    b.box((0, 2.0, 0.12), (0.62, 0.34, 0.12), stone)
    b.box((0, 2.0, 2.18), (0.72, 0.42, 0.05), roofs[0], rot=(-0.35, 0, 0))
    # 窓・よろい戸・花箱
    for sx in (-1.28, 1.28):
        for sy in (-1, 1):
            b.box((sx, sy * 1.62, 1.72), (0.42, 0.05, 0.44), beam)
            b.box((sx, sy * 1.66, 1.72), (0.33, 0.04, 0.35), glass, bevel=0)
            b.box((sx, sy * 1.7, 1.72), (0.025, 0.02, 0.35), beam, bevel=0)
            b.box((sx, sy * 1.7, 1.72), (0.33, 0.02, 0.025), beam, bevel=0)
            for s in (-1, 1):
                b.box((sx + s * 0.55, sy * 1.65, 1.72), (0.12, 0.035, 0.42), roofs[1 % len(roofs)])
            b.box((sx, sy * 1.76, 1.2), (0.44, 0.13, 0.09), door)
            for k in range(5):
                b.ball((sx - 0.34 + k * 0.17, sy * 1.78, 1.33), 0.1, leaf if k % 2 else flower, 1, lump=0.3)
    b.export(filename)


def build_windmill():
    b = Builder()
    stone = b.mat("MillStone", "E8DCC4", 0.92)
    stone_d = b.mat("MillStoneDark", "B8A88C", 0.92)
    beam = b.mat("Beam", "754B2C", 0.85)
    roofs = [b.mat(f"MillRoof{i}", h, 0.75) for i, h in enumerate(("3E6FB5", "4F82C8", "335C9A"))]
    sail = b.mat("Sail", "F7EBD0", 0.85)
    glass = b.mat("Window", "FFDC8A", 0.3, glow=0.7)
    b.cyl((0, 0, 2.6), 1.9, 1.3, 5.2, stone, 16)
    rng = random.Random(4)
    for i in range(34):
        z = rng.uniform(0.5, 4.8)
        a = rng.uniform(0, math.tau)
        r = 1.9 - 0.6 * z / 5.2
        b.box((math.cos(a) * r, math.sin(a) * r, z), (0.05, 0.2, 0.1), stone_d, rot=(0, 0, a))
    b.cyl((0, 0, 0.22), 2.1, 2.02, 0.45, stone_d, 16)
    for z, r in ((3.4, 1.55), (5.15, 1.38)):
        b.cyl((0, 0, z), r, r, 0.14, beam, 16)
    for r in range(6):
        rad = 1.62 * (1 - r / 6.4)
        n = max(6, 16 - r * 2)
        for i in range(n):
            a = math.tau * (i + 0.5 * (r % 2)) / n
            b.box((math.cos(a) * rad * 0.86, math.sin(a) * rad * 0.86, 5.45 + r * 0.36), (0.27, math.pi * rad / n, 0.05),
                  roofs[(i + r) % 3], rot=(0, 0.92, a), bevel=0.02)
    b.cyl((0, 0, 6.35), 1.4, 0.05, 2.15, roofs[2], 14)
    b.ball((0, 0, 7.5), 0.13, beam, 1)
    b.box((0, 1.86, 0.95), (0.46, 0.12, 0.85), beam)
    b.box((0, 1.95, 0.9), (0.36, 0.08, 0.75), roofs[0])
    for z in (2.3,):
        b.box((0, 1.6, z), (0.3, 0.16, 0.36), beam)
        b.box((0, 1.74, z), (0.21, 0.05, 0.27), glass, bevel=0)
    b.flush("Mill")
    # 羽根は別オブジェクトにして、ゲーム側で回す
    hub = (0, 1.75, 4.35)
    b.cyl((0, 1.55, 4.35), 0.2, 0.2, 0.9, beam, 10, rot=(math.pi / 2, 0, 0))
    b.ball((0, 2.02, 4.35), 0.2, beam, 2)
    for k in range(4):
        a = k * math.pi / 2 + 0.45
        ca, sa = math.cos(a), math.sin(a)

        def at(u, v, y=1.88):
            return (ca * u - sa * v, y, 4.35 + sa * u + ca * v)
        b.box(at(1.5, 0), (1.5, 0.05, 0.07), beam, rot=(0, -a, 0))
        b.box(at(1.8, 0.3, 1.84), (1.12, 0.02, 0.27), sail, rot=(0, -a, 0), bevel=0)
        for u in (0.7, 1.25, 1.8, 2.35, 2.9):
            b.box(at(u, 0.3), (0.025, 0.03, 0.3), beam, rot=(0, -a, 0), bevel=0)
        b.box(at(1.8, 0.58), (1.14, 0.03, 0.03), beam, rot=(0, -a, 0), bevel=0)
    b.flush("Sails", origin=hub)
    b.export("env_windmill.glb")


def build_stall(filename, cloth_hex):
    b = Builder()
    wood = b.mat("StallWood", "A26C3D", 0.85)
    wood_d = b.mat("StallWoodDark", "7A4E2B", 0.85)
    cloth = b.mat("ClothColor", cloth_hex, 0.85)
    white = b.mat("ClothWhite", "FBF1DC", 0.85)
    fruits = [b.mat("Apple", "D8432F", 0.5), b.mat("Orange", "F09A2E", 0.55), b.mat("Leafy", "6DAA45", 0.7)]
    bread = b.mat("Bread", "D99A4E", 0.8)
    b.box((0, 0, 0.48), (1.25, 0.6, 0.46), wood)
    for i in range(6):
        b.box((-1.04 + i * 0.416, 0.62, 0.46), (0.19, 0.035, 0.42), wood_d if i % 2 else wood)
    b.box((0, 0, 0.97), (1.36, 0.72, 0.05), wood_d)
    for sx in (-1.2, 1.2):
        for sy, h in ((-0.6, 2.55), (0.75, 2.05)):
            b.cyl((sx, sy, h / 2), 0.06, 0.06, h, wood_d, 8)
    n = 8
    for i in range(n):
        x = -1.42 + (i + 0.5) * 2.84 / n
        m = cloth if i % 2 == 0 else white
        b.box((x, 0.12, 2.36), (1.42 / n, 1.02, 0.035), m, rot=(-0.33, 0, 0), bevel=0)
        b.cyl((x, 1.1, 1.98), 1.42 / n, 1.42 / n, 0.05, m, 12, rot=(math.pi / 2, 0, 0), smooth=False)
    for i, m in enumerate((*fruits, bread)):
        x = -0.98 + i * 0.65
        b.box((x, 0.22, 1.08), (0.28, 0.36, 0.08), wood, rot=(-0.16, 0, 0))
        for k in range(9):
            b.ball((x - 0.17 + (k % 3) * 0.17, 0.02 + (k // 3) * 0.19, 1.2 - (k // 3) * 0.02), (0.1, 0.1, 0.09), m, 1)
    b.box((1.62, 0.35, 0.25), (0.28, 0.28, 0.25), wood)
    for k in range(5):
        b.ball((1.5 + (k % 3) * 0.12, 0.27 + (k // 3) * 0.18, 0.53), 0.1, fruits[1], 1)
    b.export(filename)


def build_fountain():
    b = Builder()
    stone = b.mat("FountainStone", "D9D2C2", 0.8)
    stone_d = b.mat("FountainStoneDark", "AFA695", 0.85)
    water = b.mat("TownWater", "58B7DE", 0.1)
    spray = b.mat("Spray", "E4F7FF", 0.3, glow=0.35)

    def ring(z, r_out, r_in, h, mat, seg):
        for i in range(seg):
            a0, a1 = math.tau * i / seg, math.tau * (i + 1) / seg
            am = (a0 + a1) / 2
            r = (r_out + r_in) / 2
            b.box((math.cos(am) * r, math.sin(am) * r, z), ((r_out - r_in) / 2, r_out * math.tan(math.pi / seg) - 0.008, h), mat, rot=(0, 0, am), bevel=0.03)

    ring(0.2, 2.02, 1.68, 0.2, stone_d, 16)
    ring(0.46, 2.1, 1.66, 0.09, stone, 16)
    b.cyl((0, 0, 0.17), 1.72, 1.72, 0.34, water, 32, smooth=False)
    b.cyl((0, 0, 0.75), 0.42, 0.26, 1.1, stone, 12)
    b.cyl((0, 0, 1.28), 0.3, 1.0, 0.24, stone_d, 20)
    b.cyl((0, 0, 1.43), 1.04, 1.04, 0.09, stone, 20)
    b.cyl((0, 0, 1.46), 0.92, 0.92, 0.08, water, 24, smooth=False)
    b.cyl((0, 0, 1.8), 0.2, 0.13, 0.72, stone, 10)
    b.cyl((0, 0, 2.15), 0.16, 0.5, 0.16, stone_d, 16)
    b.cyl((0, 0, 2.25), 0.52, 0.52, 0.06, stone, 16)
    b.cyl((0, 0, 2.27), 0.44, 0.44, 0.06, water, 16, smooth=False)
    b.cyl((0, 0, 2.55), 0.07, 0.03, 0.6, spray, 8)
    for i in range(8):
        a = math.tau * i / 8
        for r0, z0, r1, z1, w in ((0.98, 1.47, 1.3, 0.34, 0.045), (0.5, 2.28, 0.72, 1.5, 0.03)):
            pts = [(math.cos(a) * (r0 + (r1 - r0) * t), math.sin(a) * (r0 + (r1 - r0) * t), z0 + 0.1 * math.sin(math.pi * t) - (z0 - z1) * t * t) for t in (0, 0.25, 0.5, 0.75, 1)]
            b.tube(pts, [w * 0.7, w, w, w, w * 1.3], spray, 6)
    b.export("env_fountain.glb")


# ---------------------------------------------------------------- 東側の建物

def jp_roof(b, z, hx, hy, ridge, h, mat, ridge_mat, lift=0.35):
    """軒先が反り上がる瓦屋根"""
    rows, per = 7, 10

    def ring(t, drop=0.0):
        ex = hx + (ridge - hx) * t
        ey = hy * (1 - t) + 0.06
        zz = z + h * (0.55 * t + 0.45 * t * t) - drop
        pts = []
        for cx, cy, dx, dy, along in ((-1, -1, 1, 0, 0), (1, -1, 0, 1, 1), (1, 1, -1, 0, 0), (-1, 1, 0, -1, 1)):
            for i in range(per):
                u = i / per
                x = (cx + 2 * dx * u) * ex
                y = (cy + 2 * dy * u) * ey
                corner = abs(2 * u - 1) ** 3
                pts.append(b.bm.verts.new((x, y, zz + lift * corner * (1 - t) ** 2)))
        return pts
    rings = [ring(0, 0.14)] + [ring(r / rows) for r in range(rows + 1)]
    verts = [v for r in rings for v in r]
    n = per * 4
    for a, c in zip(rings, rings[1:]):
        for i in range(n):
            b.bm.faces.new((a[i], a[(i + 1) % n], c[(i + 1) % n], c[i]))
    b.bm.faces.new(rings[0])
    b.bm.faces.new(rings[-1])
    b._finish(verts, mat, False)
    # 瓦の筋
    for s in (-1, 1):
        k = int(hx / 0.3)
        for i in range(-k, k + 1):
            pts = []
            for t in (0.0, 0.33, 0.66, 0.97):
                ex = hx + (ridge - hx) * t
                x = i / (k + 0.5) * ex
                zz = z + h * (0.55 * t + 0.45 * t * t) + lift * abs(x / ex) ** 3 * (1 - t) ** 2
                pts.append((x, s * (hy * (1 - t) + 0.06), zz + 0.03))
            b.tube(pts, [0.045] * 4, ridge_mat, 5)
    b.box((0, 0, z + h + 0.08), (ridge + 0.18, 0.14, 0.13), ridge_mat)
    for s in (-1, 1):
        b.box((s * (ridge + 0.2), 0, z + h + 0.2), (0.08, 0.17, 0.2), ridge_mat)


def build_shrine():
    b = Builder()
    stone = b.mat("Stone", "A9A296", 0.95)
    stone_d = b.mat("StoneDark", "878074", 0.95)
    red = b.mat("Vermilion", "D0402B", 0.6)
    wall = b.mat("ShrineWall", "F6EEDD", 0.9)
    wood = b.mat("ShrineWood", "7A4B2B", 0.85)
    tile = b.mat("Tile", "56657A", 0.7)
    tile_d = b.mat("TileDark", "3E4A5C", 0.7)
    gold = b.mat("Gold", "E2B04A", 0.35, 0.6)
    lamp = b.mat("Lantern", "FFC968", 0.5, glow=1.0)
    b.box((0, 0, 0.22), (2.75, 2.35, 0.24), stone, bevel=0.06)
    b.box((0, 0, 0.5), (2.5, 2.1, 0.08), wood)
    for i in range(3):
        b.box((0, 2.5 + i * 0.32, 0.36 - i * 0.12), (0.95, 0.2, 0.09), stone_d if i % 2 else stone)
    b.box((0, -0.15, 1.62), (1.95, 1.45, 1.1), wall, bevel=0)
    for sx in (-2.0, -0.72, 0.72, 2.0):
        for sy in (-1.65, 1.7):
            b.cyl((sx, sy, 1.62), 0.13, 0.13, 2.2, red, 10)
    for sy in (-1.65, 1.7):
        for z in (2.62, 2.25):
            b.box((0, sy, z), (2.2, 0.08, 0.09), red)
    for sx in (-2.0, 2.0):
        b.box((sx, 0, 2.62), (0.08, 1.75, 0.09), red)
    for sx in (-1, 1):
        b.box((sx * 0.34, 1.33, 1.45), (0.32, 0.05, 0.88), wood)
        for k in range(4):
            b.box((sx * 0.34, 1.4, 0.85 + k * 0.4), (0.3, 0.02, 0.025), gold, bevel=0)
        b.box((sx * 1.35, 1.33, 1.6), (0.42, 0.05, 0.6), lamp, bevel=0)
        for k in (-0.2, 0, 0.2):
            b.box((sx * 1.35 + k, 1.39, 1.6), (0.025, 0.02, 0.6), wood, bevel=0)
        for sy in (-1, 1):
            b.box((sx * 2.42, sy * 1.05, 0.95), (0.045, 1.0, 0.045), red)
        b.ball((sx * 1.3, 2.05, 2.1), (0.2, 0.2, 0.27), lamp, 2)
        for dz in (-0.27, 0.27):
            b.cyl((sx * 1.3, 2.05, 2.1 + dz), 0.12, 0.12, 0.06, wood, 10)
    jp_roof(b, 2.72, 3.15, 2.75, 1.7, 1.05, tile, tile_d)
    b.box((0, 0, 3.75), (1.35, 0.95, 0.42), wall, bevel=0)
    for sx in (-1.35, -0.45, 0.45, 1.35):
        for sy in (-0.95, 0.95):
            b.box((sx, sy, 3.75), (0.07, 0.07, 0.42), red)
    jp_roof(b, 4.12, 2.25, 1.9, 1.15, 1.05, tile, tile_d, 0.3)
    b.export("env_shrine.glb")


def build_torii():
    b = Builder()
    red = b.mat("Vermilion", "D0402B", 0.6)
    dark = b.mat("ToriiDark", "3B3A44", 0.7)
    gold = b.mat("Gold", "E2B04A", 0.35, 0.6)
    rope = b.mat("Rope", "E8D29A", 0.9)
    paper = b.mat("Paper", "FFFFFF", 0.9)
    for sx in (-1, 1):
        b.cyl((sx * 1.4, 0, 1.8), 0.21, 0.17, 3.7, red, 14, rot=(0, -sx * 0.04, 0))
        b.cyl((sx * 1.47, 0, 0.2), 0.29, 0.25, 0.5, dark, 14)
    b.box((0, 0, 2.82), (1.95, 0.11, 0.14), red)
    b.box((0, 0, 3.2), (0.24, 0.1, 0.3), dark)
    b.box((0, 0.11, 3.2), (0.17, 0.02, 0.22), gold, bevel=0)

    def curve(z, w, lift):
        return [(t * w, 0, z + lift * abs(t) ** 2.5) for t in (-1, -0.75, -0.5, -0.25, 0, 0.25, 0.5, 0.75, 1)]
    for z, w, r, m in ((3.5, 2.2, 0.15, red), (3.74, 2.45, 0.17, dark)):
        b.tube(curve(z, w, 0.32), [r] * 9, m, 8, smooth=False)
    b.tube([(t * 1.2, 0.02, 2.62 - 0.22 * (1 - t * t)) for t in (-1, -0.6, -0.2, 0.2, 0.6, 1)], [0.045, 0.06, 0.08, 0.08, 0.06, 0.045], rope, 8)
    for x in (-0.7, 0, 0.7):
        z = 2.62 - 0.22 * (1 - (x / 1.2) ** 2)
        for k in range(3):
            b.box((x + (0.05 if k % 2 else -0.05), 0.03, z - 0.12 - k * 0.12), (0.055, 0.008, 0.06), paper, bevel=0)
    b.export("env_torii.glb")


def build_bridge():
    b = Builder()
    red = b.mat("Vermilion", "D0402B", 0.6)
    wood = b.mat("BridgeWood", "A5713F", 0.85)
    wood_d = b.mat("BridgeWoodDark", "8A5A30", 0.85)
    gold = b.mat("Gold", "E2B04A", 0.35, 0.6)

    def arc(t):
        return (1 - t * t) * 0.10

    def rail(t):
        return (1 - t * t) * 0.42
    n = 17
    for i in range(n):
        t = 2 * i / (n - 1) - 1
        b.box((t * 2.3, 0, arc(t) + 0.08), (0.145, 1.0, 0.05), wood if i % 2 else wood_d, rot=(0, 0.08 * t, 0))
    ts = [2 * i / 10 - 1 for i in range(11)]
    for sy in (-1.0, 1.0):
        for dz, r in ((0.85, 0.065), (0.52, 0.045), (0.02, 0.09)):
            b.tube([(t * 2.35, sy, (rail(t) if dz > 0.1 else arc(t)) + dz) for t in ts], [r] * 11, red, 8)
        for t in (-1, -0.5, 0, 0.5, 1):
            z = rail(t)
            b.cyl((t * 2.3, sy, (z + 0.96) / 2), 0.085, 0.085, z + 1.0, red, 10)
            b.ball((t * 2.3, sy, z + 1.06), (0.095, 0.095, 0.13), gold, 2)
    b.export("env_bridge.glb")


def build_stone_lantern():
    b = Builder()
    stone = b.mat("LanternStone", "A9A296", 0.95)
    stone_d = b.mat("LanternStoneDark", "857E72", 0.95)
    lamp = b.mat("Lantern", "FFC968", 0.5, glow=1.6)
    moss = b.mat("Moss", "7C9A55", 0.95)
    b.cyl((0, 0, 0.09), 0.36, 0.32, 0.18, stone_d, 6, smooth=False)
    b.cyl((0, 0, 0.52), 0.13, 0.11, 0.75, stone, 10)
    b.cyl((0, 0, 0.94), 0.16, 0.31, 0.14, stone_d, 6, smooth=False)
    b.box((0, 0, 1.17), (0.15, 0.15, 0.15), lamp, bevel=0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * 0.17, sy * 0.17, 1.17), (0.045, 0.045, 0.17), stone)
    b.cyl((0, 0, 1.43), 0.46, 0.1, 0.24, stone, 6, smooth=False)
    b.ball((0, 0, 1.6), (0.08, 0.08, 0.11), stone_d, 1)
    b.ball((0.16, 0.12, 1.42), (0.15, 0.13, 0.05), moss, 1)
    b.export("env_stone_lantern.glb")


# ---------------------------------------------------------------- 小物

def build_boat():
    b = Builder()
    wood = b.mat("BoatWood", "9C6636", 0.85)
    dark = b.mat("BoatDark", "6E4425", 0.85)
    n = 9
    outer, inner = [], []
    for i in range(n):
        t = 2 * i / (n - 1) - 1
        w = 0.62 * (1 - abs(t) ** 2.6) + 0.03
        sheer = 0.38 + 0.16 * t * t
        for store, k, base in ((outer, 1.0, 0.0), (inner, 0.86, 0.1)):
            store.append([b.bm.verts.new((math.sin(a) * w * k, t * 1.45 * (0.97 if store is inner else 1.0), base + (sheer - base) * (1 - math.cos(a)))) for a in (-math.pi / 2, -1.0, -0.5, 0, 0.5, 1.0, math.pi / 2)])
    for store in (outer, inner):
        for p, q in zip(store, store[1:]):
            for j in range(6):
                b.bm.faces.new((p[j], p[j + 1], q[j + 1], q[j]))
    for j in (0, 6):
        for i in range(n - 1):
            b.bm.faces.new((outer[i][j], outer[i + 1][j], inner[i + 1][j], inner[i][j]))
    for i in (0, n - 1):
        for j in range(6):
            b.bm.faces.new((outer[i][j], outer[i][j + 1], inner[i][j + 1], inner[i][j]))
    b._finish([v for s in (outer, inner) for r in s for v in r], wood, False)
    for s in (-1, 1):
        b.tube([(s * (0.62 * (1 - abs(t) ** 2.6) + 0.03), t * 1.45, 0.4 + 0.16 * t * t) for t in [2 * i / 8 - 1 for i in range(9)]], [0.04] * 9, dark, 6)
    for y in (-0.55, 0.35):
        b.box((0, y, 0.27), (0.5, 0.13, 0.03), dark)
    b.cyl((0.35, 0.1, 0.45), 0.025, 0.025, 1.7, dark, 6, rot=(1.45, 0, 0.35))
    b.box((0.62, 0.86, 0.54), (0.09, 0.2, 0.02), dark, rot=(0.1, 0, 0.35))
    b.export("env_boat.glb")


def build_dock():
    b = Builder()
    mats = [b.mat(f"Dock{i}", h, 0.88) for i, h in enumerate(("A87646", "966537", "B58352"))]
    dark = b.mat("DockPost", "6E4A2C", 0.9)
    rope = b.mat("Rope", "D9C08A", 0.9)
    for i in range(12):
        b.box((0, -1.55 + i * 0.282, 0.3), (0.95, 0.13, 0.04), mats[(i * 5) % 3], rot=(0, 0, 0.012 * (i % 3 - 1)))
    for sx in (-0.88, 0.88):
        b.box((sx, 0, 0.22), (0.06, 1.65, 0.06), dark)
        for y in (-1.5, 0, 1.5):
            b.cyl((sx, y, 0.32), 0.09, 0.08, 1.0, dark, 9)
            b.cyl((sx, y, 0.66), 0.1, 0.1, 0.07, rope, 9)
    b.export("env_dock.glb")


def build_fence():
    b = Builder()
    wood = b.mat("FenceWood", "A87A4C", 0.9)
    wood_d = b.mat("FenceWoodDark", "8A6038", 0.9)
    for x in (-1.0, 0.0):
        b.cyl((x, 0, 0.42), 0.075, 0.065, 0.9, wood_d, 8)
        b.cyl((x, 0, 0.9), 0.07, 0.01, 0.1, wood_d, 8)
    for z, r in ((0.35, 0.015), (0.67, -0.02)):
        b.box((0, 0.0, z), (1.0, 0.032, 0.06), wood, rot=(0, r, 0))
    b.export("env_fence.glb")


def build_lamp():
    b = Builder()
    iron = b.mat("Iron", "3D4350", 0.6, 0.3)
    glass = b.mat("LampGlass", "FFE2A0", 0.3, glow=1.8)
    gold = b.mat("Brass", "D9A441", 0.35, 0.6)
    flower = b.mat("LampFlower", "F2718B", 0.7)
    leaf = b.mat("LampLeaf", "5C9C45", 0.85)
    b.cyl((0, 0, 0.12), 0.24, 0.17, 0.24, iron, 8, smooth=False)
    b.cyl((0, 0, 1.3), 0.065, 0.05, 2.3, iron, 8)
    b.cyl((0, 0, 0.42), 0.1, 0.1, 0.07, gold, 8)
    b.cyl((0, 0, 2.48), 0.1, 0.17, 0.09, iron, 6, smooth=False)
    b.cyl((0, 0, 2.68), 0.13, 0.17, 0.32, glass, 6, smooth=False)
    b.cyl((0, 0, 2.94), 0.24, 0.05, 0.2, iron, 6, smooth=False)
    b.ball((0, 0, 3.07), 0.05, gold, 1)
    b.box((0.2, 0, 2.05), (0.2, 0.02, 0.02), iron, bevel=0)
    b.ball((0.36, 0, 1.78), (0.19, 0.19, 0.16), leaf, 2, lump=0.4)
    for i in range(7):
        a = math.tau * i / 7
        b.ball((0.36 + math.cos(a) * 0.16, math.sin(a) * 0.16, 1.8 + 0.05 * (i % 2)), 0.055, flower, 1)
    b.export("env_lamp.glb")


def build_barrel_crate():
    b = Builder()
    wood = b.mat("BarrelWood", "A46E3E", 0.88)
    wood_d = b.mat("BarrelWoodDark", "80532E", 0.88)
    iron = b.mat("Hoop", "5A5F68", 0.5, 0.5)
    for k, (z, r1, r2) in enumerate(((0.2, 0.28, 0.34), (0.6, 0.34, 0.28))):
        b.cyl((-0.35, 0, z), r1, r2, 0.4, wood, 14)
    for z, r in ((0.12, 0.315), (0.4, 0.352), (0.68, 0.315)):
        b.cyl((-0.35, 0, z), r, r, 0.05, iron, 14)
    b.cyl((-0.35, 0, 0.8), 0.25, 0.25, 0.03, wood_d, 14)
    b.box((0.42, 0.05, 0.3), (0.32, 0.32, 0.3), wood)
    for s in (-1, 1):
        for z in (0.06, 0.54):
            b.box((0.42, 0.05 + s * 0.33, z), (0.34, 0.025, 0.055), wood_d)
            b.box((0.42 + s * 0.33, 0.05, z), (0.025, 0.34, 0.055), wood_d)
    b.box((0.42, 0.05, 0.61), (0.34, 0.34, 0.025), wood_d)
    b.export("env_barrel.glb")


def build_rocks():
    for name, ore in (("env_rock.glb", False), ("env_ore.glb", True)):
        b = Builder()
        rock = b.mat("Rock", "938E8C", 0.95)
        rock_d = b.mat("RockDark", "76716F", 0.95)
        moss = b.mat("Moss", "7FA653", 0.95)
        parts = [((0, 0, 0.45), (0.95, 0.8, 0.75)), ((0.78, 0.25, 0.28), (0.5, 0.48, 0.42)), ((-0.72, 0.3, 0.25), (0.46, 0.42, 0.36))]
        for i, (loc, r) in enumerate(parts):
            b.ball(loc, r, rock if i % 2 == 0 else rock_d, 2, lump=0.55, freq=1.5, smooth=False, seed=i + 2)
        b.ball((-0.15, 0.12, 1.1), (0.42, 0.36, 0.1), moss, 2, lump=0.4)
        if ore:
            copper = b.mat("Copper", "E88A3C", 0.35, 0.35, glow=0.25)
            shine = b.mat("CopperLight", "FFC078", 0.3, 0.3, glow=0.4)
            for i, (x, y, z, h, rx, ry) in enumerate(((0.1, -0.5, 0.85, 0.75, 0.6, 0.1), (0.42, -0.3, 0.95, 0.6, 0.35, 0.55), (-0.3, -0.42, 0.85, 0.62, 0.5, -0.45), (0.85, -0.05, 0.62, 0.45, 0.4, 0.5), (-0.78, 0.0, 0.52, 0.42, 0.5, -0.5), (0.05, 0.1, 1.2, 0.55, 0.05, 0.1))):
                rot = Euler((rx, ry, i))
                b.cyl((x, y, z), 0.12, 0.13, h * 0.7, copper if i % 2 else shine, 6, rot=rot, smooth=False)
                tip = Vector((x, y, z)) + rot.to_matrix() @ Vector((0, 0, h * 0.35 + 0.1))
                b.cyl(tip, 0.13, 0.01, 0.2, shine, 6, rot=rot, smooth=False)
        b.export(name)


def build_ruin_pillar():
    for name, h, broken in (("env_pillar.glb", 3.2, False), ("env_pillar_broken.glb", 1.7, True)):
        b = Builder()
        rng = random.Random(9)
        stone = b.mat("RuinStone", "A9A3A8", 0.95)
        stone_d = b.mat("RuinStoneDark", "878189", 0.95)
        moss = b.mat("Moss", "7FA653", 0.95)
        rune = b.mat("Rune", "6FD6E8", 0.4, glow=1.2)
        b.box((0, 0, 0.16), (0.68, 0.68, 0.16), stone_d, bevel=0.06)
        n = int(h / 0.55)
        for i in range(n):
            z = 0.32 + (i + 0.5) * 0.55
            b.cyl((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), z), 0.47, 0.46, 0.53, stone if i % 2 else stone_d, 10, rot=(0, 0, rng.uniform(0, 1)), smooth=False)
        if broken:
            b.ball((0.05, 0, 0.32 + n * 0.55), (0.4, 0.38, 0.22), stone, 2, lump=0.9, smooth=False)
            for i in range(4):
                b.ball((rng.uniform(-1.2, 1.2), rng.uniform(-1.2, 1.2), 0.14), rng.uniform(0.16, 0.3), stone_d, 1, lump=0.6, smooth=False, seed=i)
        else:
            b.box((0, 0, 0.32 + n * 0.55 + 0.13), (0.62, 0.62, 0.14), stone, bevel=0.06)
        b.box((0, 0.455, 1.05), (0.05, 0.03, 0.25), rune, bevel=0)
        b.box((0, 0.455, 1.05), (0.17, 0.03, 0.045), rune, rot=(0, 0.6, 0), bevel=0)
        for i in range(5):
            a = rng.uniform(0, math.tau)
            b.ball((math.cos(a) * 0.45, math.sin(a) * 0.45, rng.uniform(0.3, h * 0.7)), (0.17, 0.17, 0.12), moss, 1, lump=0.4)
        b.export(name)


def build_flowerbed():
    b = Builder()
    rng = random.Random(2)
    stone = b.mat("BedStone", "B7AD9C", 0.95)
    soil = b.mat("Soil", "6B4A30", 0.98)
    leaf = b.mat("BedLeaf", "5C9C45", 0.85)
    colors = [b.mat(f"BedFlower{i}", h, 0.7) for i, h in enumerate(("F2718B", "FFD257", "FFFFFF", "B48BE4"))]
    for i in range(14):
        a = math.tau * i / 14
        b.ball((math.cos(a) * 0.95, math.sin(a) * 0.6, 0.1), (0.2, 0.17, 0.15), stone, 1, lump=0.35, smooth=False, seed=i)
    b.cyl((0, 0, 0.08), 0.62, 0.62, 0.14, soil, 14)
    for v in b.bm.verts:
        if v.co.length < 0.7 and abs(v.co.z) < 0.2 and len(v.link_faces) and v.link_faces[0].material_index == soil:
            v.co.x *= 1.45
            v.co.y *= 0.92
    for i in range(30):
        a, r = rng.uniform(0, math.tau), math.sqrt(rng.random())
        x, y, h = math.cos(a) * r * 0.78, math.sin(a) * r * 0.45, rng.uniform(0.3, 0.46)
        b.ball((x, y, h * 0.5), (0.09, 0.09, 0.14), leaf, 1)
        b.ball((x, y, h), (0.085, 0.085, 0.06), colors[i % 4], 1)
    b.export("env_flowerbed.glb")


def build_crop():
    b = Builder()
    rng = random.Random(8)
    soil = b.mat("FieldSoil", "7A5232", 0.98)
    leaf = b.mat("CropLeaf", "5FA544", 0.85)
    pumpkin = b.mat("Pumpkin", "EE8B2D", 0.7)
    stem = b.mat("Stem", "5B7A35", 0.85)
    for r in range(3):
        b.ball((0, -0.42 + r * 0.42, 0.04), (0.66, 0.19, 0.15), soil, 2, lump=0.2)
        for k in range(3):
            x, y = -0.42 + k * 0.42, -0.42 + r * 0.42
            if (r + k) % 2 == 0:
                for s in range(5):
                    a = math.tau * s / 5
                    b.ball((x + math.cos(a) * 0.08, y + math.sin(a) * 0.08, 0.27), (0.085, 0.085, 0.09), pumpkin, 1)
                b.cyl((x, y, 0.38), 0.022, 0.015, 0.1, stem, 5)
            for s in range(4):
                a = rng.uniform(0, math.tau)
                b.ball((x + math.cos(a) * 0.14, y + math.sin(a) * 0.12, 0.21), (0.1, 0.07, 0.06), leaf, 1)
    b.export("env_crop.glb")


def build_signpost():
    b = Builder()
    wood = b.mat("SignWood", "B07C48", 0.88)
    wood_d = b.mat("SignWoodDark", "7A5230", 0.88)
    stone = b.mat("SignStone", "A79F92", 0.95)
    leaf = b.mat("SignLeaf", "5C9C45", 0.85)
    b.cyl((0, 0, 0.6), 0.075, 0.065, 1.35, wood_d, 8)
    b.box((0, -0.06, 1.05), (0.62, 0.05, 0.26), wood, bevel=0.04)
    for s in (-1, 1):
        b.box((0, -0.075, 1.05 + s * 0.25), (0.66, 0.055, 0.035), wood_d)
        b.box((s * 0.63, -0.075, 1.05), (0.035, 0.055, 0.28), wood_d)
    for k in range(3):
        b.box((-0.05, -0.115, 0.94 + k * 0.11), (0.38 - 0.07 * (k % 2), 0.008, 0.018), wood_d, bevel=0)
    for i in range(4):
        a = math.tau * i / 4 + 0.4
        b.ball((math.cos(a) * 0.17, math.sin(a) * 0.17, 0.05), 0.12, stone if i % 2 else leaf, 1, lump=0.4)
    b.export("env_signpost.glb")


def build_lily():
    b = Builder()
    pad = b.mat("LilyPad", "4E9C4B", 0.7)
    petal = b.mat("LotusPetal", "FFC3D8", 0.6)
    center = b.mat("LotusCenter", "FFE27A", 0.6)
    n = 14
    for ox, oy, r in ((0, 0, 0.42), (0.62, 0.2, 0.3), (-0.2, 0.62, 0.26)):
        pts = [(ox, oy, 0.02)] + [(ox + math.cos(a) * r, oy + math.sin(a) * r, 0.02) for a in (0.25 + (math.tau - 0.5) * i / n for i in range(n + 1))]
        for i in range(1, n + 1):
            b.poly([pts[0], pts[i], pts[i + 1]], pad)
    for ring, (cnt, rad, tilt) in enumerate(((7, 0.12, 0.35), (5, 0.06, 0.8))):
        for i in range(cnt):
            a = math.tau * i / cnt + ring * 0.4
            b.ball((math.cos(a) * rad, math.sin(a) * rad, 0.09 + ring * 0.04), (0.075, 0.075, 0.05 + 0.04 * ring), petal, 1)
    b.ball((0, 0, 0.16), 0.045, center, 1)
    b.export("env_lily.glb")


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    build_astral_tree()
    build_tree("env_tree_oak.glb", "4E8F3A", "7DBB4B", 1)
    build_tree("env_tree_sakura.glb", "EC94B4", "FFC4D8", 2, "6E4A3A")
    build_pine()
    build_bush("env_bush.glb")
    build_bush("env_bush_flower.glb", "FF9DB5")
    build_cottage("env_house_west.glb", ("C9553A", "D8664A", "B5472F"))
    build_cottage("env_house_blue.glb", ("4470AE", "5583C2", "385F98"))
    build_windmill()
    build_stall("env_stall.glb", "D8523F")
    build_stall("env_stall_blue.glb", "4D8FCB")
    build_fountain()
    build_shrine()
    build_torii()
    build_bridge()
    build_stone_lantern()
    build_boat()
    build_dock()
    build_fence()
    build_lamp()
    build_barrel_crate()
    build_rocks()
    build_ruin_pillar()
    build_flowerbed()
    build_crop()
    build_signpost()
    build_lily()
    print("=== TOWN ASSETS DONE ===")
