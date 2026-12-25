class_name WorldBuilder
extends RefCounted
## エテルニア・ライフ・オンライン — ソラリスの街と周辺の景色を組み立てる
## モデルは assets-work/build_town_assets.py（Blender）で生成したもの。見た目だけを扱い、当たり判定は持たない

const MODELS: String = "res://assets/models/"
const TREE_POS := Vector3(0.0, 0.0, -5.0)
const POND_POS := Vector3(0.0, 0.0, 14.5)
const ARENA_POS := Vector3(0.0, 0.0, -22.0)
const PLAZA_R: float = 8.4
const ARENA_R: float = 6.8
const EDGE: float = 29.0

## 土の小道 [始点x, 始点z, 終点x, 終点z, 半幅]
const PATHS: Array = [
	[-8.2, 0.4, -12.2, 0.8, 0.85], [-12.2, 0.8, -15.2, -1.4, 0.75], [-15.2, -1.4, -16.0, -5.4, 0.6], [-16.0, -5.4, -15.0, -7.0, 0.6],
	[-3.4, 7.6, -5.8, 10.6, 0.75], [-5.8, 10.6, -8.4, 11.2, 0.7],
	[0.0, 8.2, 0.0, 10.0, 0.95],
	[8.2, 0.5, 12.4, 1.0, 0.8], [12.4, 1.0, 13.0, 2.4, 0.7], [12.4, 1.0, 12.2, -0.2, 0.7],
	[6.6, -4.0, 11.2, -6.0, 0.75], [11.2, -6.0, 12.0, -8.5, 0.8], [12.0, -8.5, 13.3, -11.1, 0.85],
	[0.0, -28.6, 0.0, -34.0, 1.2],
]
## 小川と池 [始点x, 始点z, 終点x, 終点z, 半幅]
const WATERS: Array = [
	[8.1, -7.4, 9.0, -5.0, 0.62], [9.0, -5.0, 9.7, -3.2, 0.70], [9.7, -3.2, 9.9, 0.0, 0.74], [9.9, 0.0, 9.8, 4.0, 0.78],
	[9.8, 4.0, 8.4, 8.0, 0.82], [8.4, 8.0, 6.2, 11.0, 0.90], [6.2, 11.0, 3.0, 13.4, 1.0],
	[0.0, 14.5, 0.0, 14.5, 4.15],
]
## 草や茂みを置かない円 [x, z, 半径]
const KEEP_CLEAR: Array = [
	[0.0, 0.0, 9.0], [0.0, -5.0, 3.0], [0.0, -22.0, 7.6], [-13.5, -9.0, 3.2], [-13.5, -4.7, 3.2], [-9.5, 8.8, 3.1],
	[-17.5, -3.5, 2.6], [14.5, -13.5, 3.6], [11.5, -1.5, 1.6], [14.0, 3.5, 1.6], [7.8, -9.4, 1.6],
]

static var _mesh_cache: Dictionary = {}

static func make_mat(color: Color, roughness: float = 0.75, emission: Color = Color.BLACK, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = roughness
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission != Color.BLACK:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = 1.35
	return mat

## 石畳。ワールド座標で貼るので、広場と街道の継ぎ目で模様がずれない
static func make_stone_mat(tint: Color, tile_m: float = 7.0) -> StandardMaterial3D:
	var mat := make_mat(tint, 0.92)
	var tex: Texture2D = load("res://assets/textures/cobblestone_plaza.png") if ResourceLoader.exists("res://assets/textures/cobblestone_plaza.png") else null
	if tex != null:
		mat.albedo_texture = tex
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE / tile_m
	return mat

static func _place_glb(parent: Node3D, file: String, pos: Vector3, yaw_deg: float = 0.0, scale_val: float = 1.0) -> Node3D:
	var inst := PlayerAvatar.instantiate_glb(MODELS + file)
	if inst != null:
		inst.position = pos
		inst.rotation_degrees.y = yaw_deg
		inst.scale = Vector3.ONE * scale_val
		parent.add_child(inst)
	return inst

static func build_visual_world(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Scenery"
	parent.add_child(root)

	var fader := SceneryFader.new()
	fader.name = "SceneryFader"
	fader.world = parent
	root.add_child(fader)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225  # 誰の画面でも同じ景色にする

	_build_ground(root)
	_build_plaza(root, fader)
	_build_road_and_arena(root, fader)
	_build_pond(root, fader, rng)
	_build_west_quarter(root, fader)
	_build_east_quarter(root, fader)
	_build_gather_spots(root, fader, rng)
	_build_wilds(root, fader, rng)
	_build_grass_and_flowers(root, rng)
	_build_ambient_particles(root)

# ------------------------------------------------------------------ 地面

static func _build_ground(root: Node3D) -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(150.0, 150.0)
	ground.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ground.gdshader")
	mat.set_shader_parameter("grass_tex", load("res://assets/textures/grass_painted.png"))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	var ntex := NoiseTexture2D.new()
	ntex.noise = noise
	ntex.seamless = true
	ntex.width = 256
	ntex.height = 256
	mat.set_shader_parameter("noise_tex", ntex)
	_set_segments(mat, "path", PATHS, 24)
	_set_segments(mat, "water", WATERS, 14)
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)

static func _set_segments(mat: ShaderMaterial, key: String, segs: Array, cap: int) -> void:
	var pts := PackedVector4Array()
	var widths := PackedFloat32Array()
	pts.resize(cap)
	widths.resize(cap)
	for i in range(segs.size()):
		var s: Array = segs[i]
		pts[i] = Vector4(s[0], s[1], s[2], s[3])
		widths[i] = s[4]
	mat.set_shader_parameter(key + "_seg", pts)
	mat.set_shader_parameter(key + "_w", widths)
	mat.set_shader_parameter(key + "_count", segs.size())

static func _segment_gap(p: Vector2, segs: Array) -> float:
	var best: float = INF
	for s in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(s[0], s[1]), Vector2(s[2], s[3]))
		best = minf(best, p.distance_to(q) - float(s[4]))
	return best

## 小道・水面・建物・街道をよけて、物を置ける場所かどうか
static func _is_open(x: float, z: float, margin: float) -> bool:
	if absf(x) < 1.9 + margin and z < -6.0 and z > -30.0:
		return false
	for c in KEEP_CLEAR:
		if Vector2(x - c[0], z - c[1]).length() < float(c[2]) + margin:
			return false
	var p := Vector2(x, z)
	return _segment_gap(p, PATHS) > margin and _segment_gap(p, WATERS) > margin + 0.3

# ------------------------------------------------------------------ まとめて並べる部品

static func _glb_mesh(file: String) -> Mesh:
	if not _mesh_cache.has(file):
		var inst := PlayerAvatar.instantiate_glb(MODELS + file)
		var found: Array = inst.find_children("*", "MeshInstance3D", true, false) if inst != null else []
		_mesh_cache[file] = found[0].mesh if not found.is_empty() else null
		if inst != null:
			inst.free()
	return _mesh_cache[file]

static func _scatter(root: Node3D, mesh: Mesh, xforms: Array, shadow: bool = true, colors: Array = [], mat: Material = null) -> MultiMeshInstance3D:
	if mesh == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

static func _xf(x: float, y: float, z: float, yaw: float, s: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, y, z))

## 円形の縁石
static func _build_curb(root: Node3D, center: Vector3, radius: float, tint: Color, stone_len: float = 0.62) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.34, 0.16, stone_len * 0.94)
	var mat := make_mat(Color.WHITE, 0.95)
	mat.vertex_color_use_as_albedo = true
	var xf: Array = []
	var cols: Array = []
	var n: int = int(TAU * radius / stone_len)
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var p := center + Vector3(cos(a) * radius, 0.0, sin(a) * radius)
		if absf(p.x) < 1.55 and (absf(p.z + 8.2) < 0.7 or absf(p.z + 15.4) < 0.9):
			continue  # 街道の出入口は開けておく
		xf.append(_xf(p.x, 0.02, p.z, -a, 1.0))
		cols.append(tint.darkened(0.05 * float((i * 7) % 4)))
	_scatter(root, mesh, xf, true, cols, mat)

static func _fence_line(xf: Array, a: Vector2, b: Vector2) -> void:
	var n: int = maxi(1, roundi(a.distance_to(b) / 2.0))
	var dir := (b - a).normalized()
	var stretch: float = a.distance_to(b) / (2.0 * float(n))
	for i in range(n):
		var c := a + dir * (2.0 * stretch) * (float(i) + 0.5)
		var basis := Basis(Vector3.UP, -dir.angle()) * Basis.from_scale(Vector3(stretch, 1.0, 1.0))
		xf.append(Transform3D(basis, Vector3(c.x, 0.0, c.y)))

static func _near_label(parent: Node3D, fader: SceneryFader, text: String, pos: Vector3, color: Color, height: float = 0.30, over_leaves: bool = false) -> void:
	var lbl := OverheadUi.make_label(height, color, over_leaves)
	lbl.text = text
	lbl.position = pos
	parent.add_child(lbl)
	fader.add_label(lbl)

static func _build_signpost(parent: Node3D, fader: SceneryFader, pos: Vector3, text: String, yaw: float = 0.0) -> void:
	_place_glb(parent, "env_signpost.glb", pos, yaw)
	_near_label(parent, fader, text, pos + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.95, 0.80))

# ------------------------------------------------------------------ 中央広場

static func _build_plaza(root: Node3D, fader: SceneryFader) -> void:
	var plaza := MeshInstance3D.new()
	var p_mesh := CylinderMesh.new()
	p_mesh.top_radius = PLAZA_R
	p_mesh.bottom_radius = PLAZA_R
	p_mesh.height = 0.1
	p_mesh.radial_segments = 96
	plaza.mesh = p_mesh
	plaza.position = Vector3(0.0, -0.04, 0.0)
	plaza.material_override = make_stone_mat(Color(1.0, 0.98, 0.94))
	root.add_child(plaza)
	_build_curb(root, Vector3.ZERO, PLAZA_R + 0.1, Color(0.80, 0.74, 0.64))

	_place_glb(root, "env_fountain.glb", Vector3.ZERO)

	var tree := _place_glb(root, "env_astral_tree.glb", TREE_POS, 0.0, 1.15)
	if tree != null:
		tree.name = "AstralTree"
		# 葉のかたまりより少し広めに取り、木の裏の敵も見えるようにする
		var cover: Array = [[TREE_POS + Vector3(0.0, 6.9, 0.0), 6.6], [TREE_POS + Vector3(0.0, 2.2, 0.0), 1.5]]
		fader.add_occluder(tree.find_child("Canopy", true, false), cover, SceneryFader.SEE_THROUGH_GREAT_TREE)
		fader.add_occluder(tree.find_child("Trunk", true, false), cover)
	_near_label(root, fader, "✨ 星降る大樹の広場", TREE_POS + Vector3(0.0, 2.9, 2.3), Color(1.0, 0.94, 0.62), 0.36)

	_place_glb(root, "env_stall.glb", Vector3(-5.4, 0.0, -2.9), 125.0)
	_place_glb(root, "env_stall_blue.glb", Vector3(5.4, 0.0, -2.9), -125.0)
	_place_glb(root, "env_barrel.glb", Vector3(-7.0, 0.0, -1.7), 20.0, 0.9)
	_place_glb(root, "env_barrel.glb", Vector3(7.0, 0.0, -1.9), 160.0, 0.9)

	for deg in [28.0, 68.0, 112.0, 152.0]:
		var a := deg_to_rad(deg)
		_place_glb(root, "env_lamp.glb", Vector3(cos(a) * 7.6, 0.0, sin(a) * 7.6), 0.0 if deg > 90.0 else 180.0)
	for deg in [46.0, 134.0]:
		var a := deg_to_rad(deg)
		_place_glb(root, "env_flowerbed.glb", Vector3(cos(a) * 7.0, 0.0, sin(a) * 7.0), 90.0 - deg, 1.15)
	for x in [-2.7, 2.7]:
		_place_glb(root, "env_flowerbed.glb", Vector3(x, 0.0, -6.7), 0.0, 0.9)

	# 広場を囲む生け垣（道の出入口は開ける）
	var green: Array = []
	var flower: Array = []
	for i in range(54):
		var a: float = TAU * float(i) / 54.0
		var x: float = cos(a) * 9.35
		var z: float = sin(a) * 9.35
		if (absf(x) < 2.6 and z < 0.0) or _segment_gap(Vector2(x, z), PATHS) < 0.6 or _segment_gap(Vector2(x, z), WATERS) < 0.75:
			continue
		(flower if i % 4 == 0 else green).append(_xf(x, 0.0, z, a * 3.0, 0.92))
	_scatter(root, _glb_mesh("env_bush.glb"), green)
	_scatter(root, _glb_mesh("env_bush_flower.glb"), flower)

	_build_signpost(root, fader, Vector3(2.5, 0.0, -8.0), "⬆ 冒険草原・ボス遺跡")
	_build_signpost(root, fader, Vector3(-7.7, 0.0, 1.7), "⬅ 伐採の森・農園・風車")
	_build_signpost(root, fader, Vector3(7.7, 0.0, 1.8), "➡ 採掘の岩場・桜の社")

# ------------------------------------------------------------------ 北の街道とボス遺跡

static func _build_road_and_arena(root: Node3D, fader: SceneryFader) -> void:
	var road := MeshInstance3D.new()
	var r_mesh := BoxMesh.new()
	r_mesh.size = Vector3(3.0, 0.1, 8.0)
	road.mesh = r_mesh
	road.position = Vector3(0.0, -0.042, -11.9)
	road.material_override = make_stone_mat(Color(0.94, 0.90, 0.84))
	root.add_child(road)

	var curb := BoxMesh.new()
	curb.size = Vector3(0.3, 0.14, 0.58)
	var cmat := make_mat(Color.WHITE, 0.95)
	cmat.vertex_color_use_as_albedo = true
	var xf: Array = []
	var cols: Array = []
	for i in range(11):
		for sx in [-1.6, 1.6]:
			xf.append(_xf(sx, 0.02, -8.95 - float(i) * 0.62, 0.0, 1.0))
			cols.append(Color(0.76, 0.70, 0.61).darkened(0.05 * float(i % 3)))
	_scatter(root, curb, xf, true, cols, cmat)
	for z in [-10.4, -14.2]:
		_place_glb(root, "env_lamp.glb", Vector3(-2.2, 0.0, z), 180.0)
		_place_glb(root, "env_lamp.glb", Vector3(2.2, 0.0, z), 0.0)

	var arena := MeshInstance3D.new()
	var a_mesh := CylinderMesh.new()
	a_mesh.top_radius = ARENA_R
	a_mesh.bottom_radius = ARENA_R
	a_mesh.height = 0.1
	a_mesh.radial_segments = 80
	arena.mesh = a_mesh
	arena.position = ARENA_POS + Vector3(0.0, -0.038, 0.0)
	arena.material_override = make_stone_mat(Color(0.66, 0.65, 0.76), 9.0)
	root.add_child(arena)
	_build_curb(root, ARENA_POS, ARENA_R + 0.1, Color(0.56, 0.54, 0.60), 0.8)

	# 古代の紋章（床に光る二重の輪）
	for r in [2.6, 4.7]:
		var rune := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r - 0.06
		t.outer_radius = r + 0.06
		t.rings = 64
		t.ring_segments = 4
		rune.mesh = t
		rune.scale.y = 0.15
		rune.position = ARENA_POS + Vector3(0.0, 0.015, 0.0)
		rune.material_override = make_mat(Color(0.45, 0.82, 0.90), 0.5, Color(0.25, 0.60, 0.70))
		rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rune)

	for i in range(6):
		var a := deg_to_rad(float(i) * 60.0)  # 街道からの入口（南）は開けておく
		var p := ARENA_POS + Vector3(cos(a) * 6.2, 0.0, sin(a) * 6.2)
		var broken: bool = i in [0, 1, 4]
		var pillar := _place_glb(root, "env_pillar_broken.glb" if broken else "env_pillar.glb", p, rad_to_deg(atan2(p.x - ARENA_POS.x, p.z - ARENA_POS.z)), 1.1)
		if not broken:
			fader.add_occluder(pillar, [[p + Vector3(0.0, 2.2, 0.0), 1.1]])

# ------------------------------------------------------------------ 南の池

static func _build_pond(root: Node3D, _fader: SceneryFader, rng: RandomNumberGenerator) -> void:
	_place_glb(root, "env_dock.glb", POND_POS + Vector3(0.0, -0.27, -3.2))
	_place_glb(root, "env_boat.glb", POND_POS + Vector3(2.2, -0.06, -0.9), 28.0, 0.95)
	_place_glb(root, "env_boat.glb", POND_POS + Vector3(-2.3, -0.06, 0.9), -38.0, 0.88)
	for l in [[-1.9, -2.0, 0.9], [-2.9, -1.0, 0.75], [1.5, 2.0, 0.95], [2.8, 1.5, 0.7], [-0.9, 2.9, 0.85], [0.6, 0.4, 0.6]]:
		_place_glb(root, "env_lily.glb", POND_POS + Vector3(l[0], 0.0, l[1]), float(l[0]) * 70.0, l[2])
	var rocks: Array = []
	for i in range(34):
		var a: float = TAU * float(i) / 34.0 + rng.randf_range(-0.05, 0.05)
		var p := POND_POS + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(4.45, 4.8)
		if absf(p.x) < 1.5 and p.z < POND_POS.z or _segment_gap(Vector2(p.x, p.z), WATERS.slice(0, 7)) < 0.2:
			continue
		rocks.append(_xf(p.x, -0.05, p.z, rng.randf() * TAU, rng.randf_range(0.20, 0.42)))
	_scatter(root, _glb_mesh("env_rock.glb"), rocks)

# ------------------------------------------------------------------ 西：農園・風車・青い屋根の家

static func _build_west_quarter(root: Node3D, fader: SceneryFader) -> void:
	var farm := Vector3(-13.5, 0.0, -9.0)
	var red := _place_glb(root, "env_house_west.glb", farm, 145.0)
	if red != null:
		red.name = "RedHouse"
		fader.add_occluder(red, [[farm + Vector3(0.0, 2.3, 0.0), 2.7]])
	_place_glb(root, "env_barrel.glb", farm + Vector3(2.7, 0.0, 1.3), 40.0)

	for row in range(2):
		for col in range(3):
			_place_glb(root, "env_crop.glb", farm + Vector3(-1.4 + float(col) * 1.4, 0.0, 3.6 + float(row) * 1.4), 0.0, 0.95)

	var blue_pos := Vector3(-9.5, 0.0, 8.8)
	var blue := _place_glb(root, "env_house_blue.glb", blue_pos, -150.0)
	if blue != null:
		blue.name = "BlueHouse"
		fader.add_occluder(blue, [[blue_pos + Vector3(0.0, 2.3, 0.0), 2.7]])
	_place_glb(root, "env_barrel.glb", blue_pos + Vector3(2.9, 0.0, -0.4), -20.0)
	_place_glb(root, "env_flowerbed.glb", Vector3(-6.6, 0.0, 12.0), 20.0, 0.95)
	_place_glb(root, "env_flowerbed.glb", Vector3(-10.9, 0.0, 12.2), -25.0, 0.95)

	var mill_pos := Vector3(-17.5, 0.0, -3.5)
	var mill := _place_glb(root, "env_windmill.glb", mill_pos, 160.0, 1.05)
	if mill != null:
		mill.name = "Windmill"
		fader.add_occluder(mill, [[mill_pos + Vector3(0.0, 2.0, 0.0), 2.1], [mill_pos + Vector3(0.0, 5.2, 0.0), 2.2]])
		var sails := mill.find_child("Sails", true, false) as Node3D
		if sails != null:
			sails.create_tween().set_loops().tween_property(sails, "rotation:z", TAU, 16.0).from(0.0)

	var fences: Array = []
	_fence_line(fences, Vector2(-11.2, -6.4), Vector2(-11.2, -3.2))
	_fence_line(fences, Vector2(-11.2, -3.2), Vector2(-15.0, -3.2))
	_fence_line(fences, Vector2(-7.0, 13.0), Vector2(-12.6, 13.0))
	_fence_line(fences, Vector2(-12.6, 13.0), Vector2(-12.6, 8.0))
	_scatter(root, _glb_mesh("env_fence.glb"), fences)
	_build_signpost(root, fader, Vector3(-10.4, 0.0, -6.2), "🏡 農園区画")

# ------------------------------------------------------------------ 東：小川・太鼓橋・桜の社

static func _build_east_quarter(root: Node3D, fader: SceneryFader) -> void:
	_place_glb(root, "env_bridge.glb", Vector3(9.0, -0.12, -5.0), 25.0, 0.95)
	_place_glb(root, "env_dock.glb", Vector3(9.9, -0.27, 0.6), 90.0, 0.9)
	# 小川の湧き口
	for r in [[7.5, -8.0, 0.75, 20.0], [8.6, -8.3, 0.55, 140.0], [7.0, -7.0, 0.4, 260.0]]:
		_place_glb(root, "env_rock.glb", Vector3(r[0], -0.1, r[1]), r[3], r[2])

	var torii_pos := Vector3(12.0, 0.0, -8.5)
	var torii := _place_glb(root, "env_torii.glb", torii_pos, 153.0)
	fader.add_occluder(torii, [[torii_pos + Vector3(0.0, 3.0, 0.0), 1.9]])
	var shrine_pos := Vector3(14.5, 0.0, -13.5)
	var shrine := _place_glb(root, "env_shrine.glb", shrine_pos, 153.0, 1.05)
	if shrine != null:
		shrine.name = "Shrine"
		fader.add_occluder(shrine, [[shrine_pos + Vector3(0.0, 3.0, 0.0), 3.3]])

	for l in [[10.0, -7.6], [12.6, -4.4], [11.6, -10.6], [14.3, -9.4]]:
		_place_glb(root, "env_stone_lantern.glb", Vector3(l[0], 0.0, l[1]), 153.0, 1.05)

	for s in [[16.4, -7.2, 15.0, 1.05], [9.2, -10.9, -30.0, 0.92], [18.6, -11.8, 40.0, 1.12], [10.9, -16.0, -60.0, 0.96], [17.9, -17.2, 100.0, 1.0]]:
		_place_tree(root, fader, "env_tree_sakura.glb", Vector3(s[0], 0.0, s[1]), s[2], s[3])
	_build_signpost(root, fader, Vector3(13.6, 0.0, -6.0), "🌸 東方の桜の社")

# ------------------------------------------------------------------ 採集場所・野原・外周の森

static func _place_tree(root: Node3D, fader: SceneryFader, file: String, pos: Vector3, yaw: float, s: float) -> void:
	var t := _place_glb(root, file, pos, yaw, s)
	var pine: bool = file == "env_pine.glb"
	fader.add_occluder(t, [[pos + Vector3(0.0, (2.2 if pine else 2.8) * s, 0.0), (1.4 if pine else 1.65) * s]], SceneryFader.SEE_THROUGH if pine else SceneryFader.SEE_THROUGH_LEAVES)

static func _build_gather_spots(root: Node3D, fader: SceneryFader, rng: RandomNumberGenerator) -> void:
	for spot in GameData.GATHER_SPOTS:
		var pos: Vector3 = spot["pos"]
		match str(spot["type"]):
			"tree":
				_place_tree(root, fader, "env_tree_oak.glb", pos, rng.randf() * 360.0, 1.05)
				_near_label(root, fader, "🌲 %s [E]" % spot["name"], pos + Vector3(0.0, 2.4, 0.0), Color(0.90, 1.0, 0.82), 0.30, true)
			"ore":
				_place_glb(root, "env_ore.glb", pos, rng.randf() * 60.0 - 30.0, 1.15)
				_near_label(root, fader, "⛏ %s [E]" % spot["name"], pos + Vector3(0.0, 2.1, 0.0), Color(1.0, 0.88, 0.66))
			"fish":
				_build_signpost(root, fader, Vector3(1.9, 0.0, 9.6), "🎣 釣り場 [E]")

static func _build_wilds(root: Node3D, fader: SceneryFader, rng: RandomNumberGenerator) -> void:
	# 歩ける範囲：まばらな木立・岩・茂み
	var bushes: Array = []
	var flowers: Array = []
	var rocks: Array = []
	var placed: Array = []
	var tries: int = 0
	while placed.size() < 40 and tries < 900:
		tries += 1
		var p := Vector2(rng.randf_range(-27.0, 27.0), rng.randf_range(-27.0, 26.0))
		if p.length() < 15.5 or not _is_open(p.x, p.y, 1.6) or (absf(p.x) < 11.0 and p.y < -9.0 and p.y > -16.0):
			continue
		if placed.any(func(q: Vector2) -> bool: return q.distance_to(p) < 3.4):
			continue
		placed.append(p)
		var east: bool = p.x > 8.0 and p.y < 2.0
		var file: String = "env_tree_sakura.glb" if east and rng.randf() < 0.65 else "env_pine.glb"
		_place_tree(root, fader, file, Vector3(p.x, 0.0, p.y), rng.randf() * 360.0, rng.randf_range(0.9, 1.25))
		for k in range(rng.randi_range(1, 3)):
			var a: float = rng.randf() * TAU
			var q := p + Vector2(cos(a), sin(a)) * rng.randf_range(1.1, 1.9)
			(rocks if k == 2 else (flowers if rng.randf() < 0.3 else bushes)).append(_xf(q.x, 0.0, q.y, a, rng.randf_range(0.4, 0.85)))
	for i in range(90):
		var p := Vector2(rng.randf_range(-27.0, 27.0), rng.randf_range(-27.0, 27.0))
		if _is_open(p.x, p.y, 0.8) and not (absf(p.x) < 11.0 and p.y < -9.0 and p.y > -16.0):
			(rocks if i % 3 == 0 else (flowers if i % 3 == 1 else bushes)).append(_xf(p.x, 0.0, p.y, rng.randf() * TAU, rng.randf_range(0.35, 0.75)))

	# 歩ける範囲の外：柵と森
	var fence: Array = []
	_fence_line(fence, Vector2(-EDGE, -EDGE), Vector2(-1.8, -EDGE))
	_fence_line(fence, Vector2(1.8, -EDGE), Vector2(EDGE, -EDGE))
	_fence_line(fence, Vector2(EDGE, -EDGE), Vector2(EDGE, EDGE))
	_fence_line(fence, Vector2(EDGE, EDGE), Vector2(-EDGE, EDGE))
	_fence_line(fence, Vector2(-EDGE, EDGE), Vector2(-EDGE, -EDGE))
	_scatter(root, _glb_mesh("env_fence.glb"), fence)
	var forest: Dictionary = {"env_pine.glb": [], "env_tree_oak.glb": [], "env_tree_sakura.glb": []}
	for gx in range(-17, 18):
		for gz in range(-16, 10):
			var x: float = float(gx) * 3.1 + rng.randf_range(-1.1, 1.1)
			var z: float = float(gz) * 3.1 + rng.randf_range(-1.1, 1.1)
			var out: float = maxf(absf(x), -z) - EDGE
			if out < 1.6 or out > 21.0 or absf(x) < 3.0 or z > 29.0:
				continue
			var file: String = "env_tree_sakura.glb" if x > 18.0 and rng.randf() < 0.22 else ("env_tree_oak.glb" if rng.randf() < 0.42 else "env_pine.glb")
			forest[file].append(_xf(x, 0.0, z, rng.randf() * TAU, rng.randf_range(1.15, 1.75)))
	for file in forest:
		_scatter(root, _glb_mesh(file), forest[file])
	for i in range(70):  # 南側はカメラの手前になるので低い茂みだけにする
		bushes.append(_xf(rng.randf_range(-34.0, 34.0), 0.0, rng.randf_range(EDGE + 0.8, EDGE + 6.0), rng.randf() * TAU, rng.randf_range(0.8, 1.4)))
	_scatter(root, _glb_mesh("env_bush.glb"), bushes)
	_scatter(root, _glb_mesh("env_bush_flower.glb"), flowers)
	_scatter(root, _glb_mesh("env_rock.glb"), rocks)

static func _build_grass_and_flowers(root: Node3D, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(5):
		var a: float = TAU * float(i) / 5.0 + 0.3
		var foot := Vector3(cos(a), 0.0, sin(a)) * 0.07
		var side := Vector3(-sin(a), 0.0, cos(a)) * 0.032
		var top := Vector3(cos(a) * 0.15, 0.20 + 0.05 * float(i % 3), sin(a) * 0.15)
		for v in [[foot - side, 0.0], [foot + side, 0.0], [top, 1.0]]:
			st.set_uv(Vector2(0.5, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://assets/shaders/grass_blade.gdshader")
	var patch := FastNoiseLite.new()
	patch.seed = 5
	patch.frequency = 0.09
	var xf: Array = []
	var cols: Array = []
	var fx: Array = []
	var fcols: Array = []
	var palette: Array = [Color(1.0, 0.98, 0.92), Color(1.0, 0.82, 0.32), Color(1.0, 0.62, 0.74), Color(0.72, 0.62, 0.95)]
	for i in range(16000):
		var x: float = rng.randf_range(-34.0, 34.0)
		var z: float = rng.randf_range(-36.0, 34.0)
		var d: float = patch.get_noise_2d(x, z)
		if d < rng.randf_range(-0.35, 0.25) or not _is_open(x, z, 0.1):
			continue
		xf.append(_xf(x, 0.0, z, rng.randf() * TAU, rng.randf_range(0.8, 1.5)))
		cols.append(Color.WHITE.darkened(rng.randf() * 0.16))
		if d > 0.18 and rng.randf() < 0.13:
			var tone: Color = palette[(int(floorf(x / 5.0)) + int(floorf(z / 5.0)) * 3 & 3)]
			for k in range(rng.randi_range(2, 5)):
				fx.append(Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 1.0) * rng.randf_range(0.8, 1.25)), Vector3(x + rng.randf_range(-0.4, 0.4), rng.randf_range(0.2, 0.32), z + rng.randf_range(-0.4, 0.4))))
				fcols.append(tone.darkened(rng.randf() * 0.08))
	_scatter(root, st.commit(), xf, false, cols, gmat)
	var head := SphereMesh.new()
	head.radius = 0.085
	head.height = 0.17
	head.radial_segments = 7
	head.rings = 3
	var fmat := make_mat(Color.WHITE, 0.8)
	fmat.vertex_color_use_as_albedo = true
	fmat.vertex_color_is_srgb = true
	_scatter(root, head, fx, false, fcols, fmat)

static func _build_ambient_particles(parent: Node3D) -> void:
	# 桜の花びら
	var petal_p := GPUParticles3D.new()
	petal_p.name = "SakuraPetals"
	petal_p.position = Vector3(4.0, 5.6, -5.0)
	petal_p.amount = 80
	petal_p.lifetime = 7.5
	petal_p.preprocess = 7.0
	petal_p.visibility_aabb = AABB(Vector3(-20.0, -8.0, -18.0), Vector3(44.0, 16.0, 40.0))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(15.0, 1.5, 13.0)
	pmat.gravity = Vector3(0.12, -0.16, 0.05)
	pmat.initial_velocity_min = 0.2
	pmat.initial_velocity_max = 0.6
	pmat.turbulence_enabled = true
	pmat.turbulence_noise_strength = 0.6
	pmat.turbulence_influence_min = 0.03
	pmat.turbulence_influence_max = 0.08
	pmat.particle_flag_rotate_y = true
	pmat.angle_min = 0.0
	pmat.angle_max = 360.0
	pmat.scale_min = 0.7
	pmat.scale_max = 1.2
	petal_p.process_material = pmat
	var petal_mesh := SphereMesh.new()
	petal_mesh.radius = 0.07
	petal_mesh.height = 0.035
	petal_mesh.radial_segments = 6
	petal_mesh.rings = 2
	petal_mesh.material = make_mat(Color(1.0, 0.66, 0.78), 0.8, Color(0.30, 0.12, 0.18))
	petal_p.draw_pass_1 = petal_mesh
	petal_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(petal_p)

	# 星降る大樹のまわりの光の粒
	var star_p := GPUParticles3D.new()
	star_p.name = "AstralSparkles"
	star_p.position = TREE_POS + Vector3(0.0, 4.0, 0.0)
	star_p.amount = 36
	star_p.lifetime = 4.2
	star_p.preprocess = 4.0
	var smat := ParticleProcessMaterial.new()
	smat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smat.emission_box_extents = Vector3(5.5, 3.0, 5.5)
	smat.gravity = Vector3(0.0, 0.10, 0.0)
	smat.initial_velocity_min = 0.05
	smat.initial_velocity_max = 0.25
	star_p.process_material = smat
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.055
	star_mesh.height = 0.11
	star_mesh.radial_segments = 8
	star_mesh.rings = 4
	star_mesh.material = make_mat(Color(1.0, 0.90, 0.50), 0.3, Color(1.0, 0.80, 0.30))
	star_p.draw_pass_1 = star_mesh
	star_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(star_p)
