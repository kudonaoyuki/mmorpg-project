class_name WorldBuilder
extends RefCounted
## エテルニア・ライフ・オンライン — フル3Dクォータービュー箱庭マップビルダー
## キービジュアル準拠のBlender製GLB建築・自然モデル（星降る大樹・2段噴水・西洋コテージ・風車・露店・鳥居・社・太鼓橋・桜・広葉樹・小舟）を配置！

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

static func make_textured_mat(tex_path: String, uv_scale: Vector3, roughness: float = 0.88, fallback_color: Color = Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = roughness
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path)
		if tex is Texture2D:
			mat.albedo_texture = tex as Texture2D
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mat.uv1_scale = uv_scale
			return mat
	mat.albedo_color = fallback_color
	return mat

static func _place_glb(parent: Node3D, res_path: String, pos: Vector3, yaw_deg: float = 0.0, scale_val: float = 1.0) -> Node3D:
	var inst := PlayerAvatar.instantiate_glb(res_path)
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

	# 1. 草原ベース地面（手描き風シームレステクスチャ）
	var ground := MeshInstance3D.new()
	var g_mesh := BoxMesh.new()
	g_mesh.size = Vector3(68.0, 1.0, 68.0)
	ground.mesh = g_mesh
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.material_override = make_textured_mat("res://assets/textures/grass_painted.png", Vector3(16.0, 16.0, 16.0), 0.92, Color(0.34, 0.64, 0.30))
	root.add_child(ground)

	# 2. 中央：自由交易都市ソラリス・石畳広場（手描き風シームレス石畳）
	var plaza := MeshInstance3D.new()
	var p_mesh := CylinderMesh.new()
	p_mesh.top_radius = 8.4
	p_mesh.bottom_radius = 8.8
	p_mesh.height = 0.14
	plaza.mesh = p_mesh
	plaza.position = Vector3(0.0, 0.07, 0.0)
	plaza.material_override = make_textured_mat("res://assets/textures/cobblestone_plaza.png", Vector3(4.5, 4.5, 4.5), 0.85, Color(0.80, 0.76, 0.68))
	root.add_child(plaza)

	# 広場中央：2段石造り噴水 (env_fountain.glb)
	var fountain := _place_glb(root, "res://assets/models/env_fountain.glb", Vector3(0.0, 0.0, 0.0), 0.0, 1.0)
	if fountain == null:
		_build_fountain_fallback(root, Vector3(0.0, 0.0, 0.0))

	# 広場北側：世界の象徴「星降る大樹」(env_astral_tree.glb)
	var tree_pos := Vector3(0.0, 0.0, -5.0)
	var astral_tree := _place_glb(root, "res://assets/models/env_astral_tree.glb", tree_pos, 0.0, 1.15)
	if astral_tree == null:
		_build_astral_tree_fallback(root, tree_pos)

	var tree_lbl := Label3D.new()
	tree_lbl.text = "✨ 星降る大樹の広場 (ソラリス) ✨"
	tree_lbl.position = tree_pos + Vector3(0.0, 8.6, 0.0)
	tree_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tree_lbl.font_size = 28
	tree_lbl.outline_size = 9
	tree_lbl.modulate = Color(1.0, 0.96, 0.72)
	root.add_child(tree_lbl)

	# 広場左右のカラフル露店屋台 (env_stall.glb)
	_place_glb(root, "res://assets/models/env_stall.glb", Vector3(-5.0, 0.0, -2.5), -135.0, 1.0)
	_place_glb(root, "res://assets/models/env_stall.glb", Vector3(5.0, 0.0, -2.5), 135.0, 1.0)

	# 北へ続く石畳の冒険街道
	var road_mat := make_textured_mat("res://assets/textures/cobblestone_plaza.png", Vector3(1.2, 1.0, 1.0), 0.86, Color(0.68, 0.66, 0.60))
	for i in range(6):
		var tile := MeshInstance3D.new()
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(3.2, 0.1, 2.2)
		tile.mesh = t_mesh
		tile.position = Vector3(0.0, 0.05, -8.5 - float(i) * 2.4)
		tile.material_override = road_mat
		root.add_child(tile)

	# 3. 北奥：レイドボス古代遺跡アリーナ
	var arena := MeshInstance3D.new()
	var a_mesh := CylinderMesh.new()
	a_mesh.top_radius = 6.8
	a_mesh.bottom_radius = 7.2
	a_mesh.height = 0.2
	arena.mesh = a_mesh
	arena.position = Vector3(0.0, 0.1, -22.0)
	arena.material_override = make_mat(Color(0.45, 0.43, 0.50), 0.8)
	root.add_child(arena)

	for angle_idx in range(6):
		var ang := deg_to_rad(float(angle_idx) * 60.0 + 30.0)
		var pillar := MeshInstance3D.new()
		var pil_mesh := CylinderMesh.new()
		pil_mesh.top_radius = 0.45
		pil_mesh.bottom_radius = 0.55
		pil_mesh.height = 3.2
		pillar.mesh = pil_mesh
		pillar.position = Vector3(cos(ang) * 6.4, 1.6, -22.0 + sin(ang) * 6.4)
		pillar.material_override = make_mat(Color(0.55, 0.53, 0.60), 0.75)
		root.add_child(pillar)

	# 4. 南側：清流の釣り池＆桟橋＆小舟×2＆睡蓮
	_build_fishing_pond(root, Vector3(0.0, 0.0, 14.5))

	# 5. 西側：西洋街区（赤屋根コテージ＆農園・青屋根コテージ・風車小屋）
	_build_farm_and_house(root, Vector3(-13.5, 0.0, -9.0))
	_place_glb(root, "res://assets/models/env_house_blue.glb", Vector3(-9.5, 0.0, 8.8), -150.0, 1.0)
	_place_glb(root, "res://assets/models/env_windmill.glb", Vector3(-17.5, 0.0, -3.5), -110.0, 1.05)

	# 6. 東側：東方の桜エリア（太鼓橋・明神鳥居・東方の社・桜並木×4）
	_build_eastern_corner(root)

	# 7. 採集スポット（木＝env_tree_oak.glb、銅鉱脈、釣り場案内看板）
	for spot in GameData.GATHER_SPOTS:
		var pos: Vector3 = spot["pos"]
		var stype: String = spot["type"]
		if stype == "tree":
			_build_tree(root, pos, spot["name"])
		elif stype == "ore":
			_build_ore_rock(root, pos, spot["name"])
		elif stype == "fish":
			_build_signpost(root, pos + Vector3(2.3, 0.0, -0.5), "🎣 釣りスポット (Eキー)")

	_build_signpost(root, Vector3(2.8, 0.0, -7.2), "⬆ 冒険草原・ボス遺跡")
	_build_signpost(root, Vector3(-7.8, 0.0, 0.0), "⬅ 伐採の森・農園・風車")
	_build_signpost(root, Vector3(7.8, 0.0, 0.0), "➡ 採掘の岩場・桜の社")

	# 8. 舞い散る黄金の星粒＆桜の花びらパーティクル＋草原の小さな3D草花デコ
	_build_ambient_particles(root)
	_build_meadow_flowers(root)

static func _build_ambient_particles(parent: Node3D) -> void:
	# 桜の花びら（ピンク）
	var petal_p := GPUParticles3D.new()
	petal_p.name = "SakuraPetals"
	petal_p.position = Vector3(2.0, 6.2, -3.5)
	petal_p.amount = 90
	petal_p.lifetime = 6.5
	petal_p.preprocess = 2.0

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(14.0, 4.0, 14.0)
	pmat.gravity = Vector3(0.4, -0.45, 0.2)
	pmat.initial_velocity_min = 0.2
	pmat.initial_velocity_max = 0.7
	pmat.angular_velocity_min = -45.0
	pmat.angular_velocity_max = 45.0
	pmat.scale_min = 0.75
	pmat.scale_max = 1.35
	petal_p.process_material = pmat

	var petal_mesh := QuadMesh.new()
	petal_mesh.size = Vector2(0.18, 0.12)
	var pm_mat := make_mat(Color(1.0, 0.76, 0.86), 0.45, Color(0.95, 0.58, 0.74), 0.90)
	pm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	petal_mesh.material = pm_mat
	petal_p.draw_pass_1 = petal_mesh
	parent.add_child(petal_p)

	# 黄金の星光オーブ（星降る大樹の周囲でふわりと浮かぶ）
	var star_p := GPUParticles3D.new()
	star_p.name = "AstralSparkles"
	star_p.position = Vector3(0.0, 4.5, -5.0)
	star_p.amount = 45
	star_p.lifetime = 4.2
	star_p.preprocess = 1.5

	var smat := ParticleProcessMaterial.new()
	smat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smat.emission_box_extents = Vector3(6.5, 3.0, 6.5)
	smat.gravity = Vector3(0.0, 0.22, 0.0)
	smat.initial_velocity_min = 0.05
	smat.initial_velocity_max = 0.25
	star_p.process_material = smat

	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.075
	star_mesh.height = 0.15
	star_mesh.material = make_mat(Color(1.0, 0.95, 0.58), 0.1, Color(1.0, 0.88, 0.35), 0.92)
	star_p.draw_pass_1 = star_mesh
	parent.add_child(star_p)

static func _build_meadow_flowers(parent: Node3D) -> void:
	var flower_root := Node3D.new()
	flower_root.name = "MeadowFlowers"
	parent.add_child(flower_root)

	var mats: Array = [
		make_mat(Color(1.0, 0.97, 0.86), 0.65), # 白い小花
		make_mat(Color(1.0, 0.86, 0.30), 0.60), # 黄色い花
		make_mat(Color(1.0, 0.72, 0.82), 0.60)  # ピンクの桜花
	]
	var stem_mat := make_mat(Color(0.24, 0.56, 0.22), 0.85)
	var spots: Array = [
		Vector3(-9.5, 0.0, 2.5), Vector3(-11.8, 0.0, 0.8), Vector3(-12.5, 0.0, 5.2),
		Vector3(-8.2, 0.0, 6.8), Vector3(-14.2, 0.0, -5.0), Vector3(-9.8, 0.0, -6.4),
		Vector3(-7.0, 0.0, -9.2), Vector3(-5.2, 0.0, -14.5), Vector3(-11.5, 0.0, -15.5),
		Vector3(9.2, 0.0, 2.2), Vector3(11.4, 0.0, 1.5), Vector3(12.2, 0.0, 5.5),
		Vector3(9.8, 0.0, 7.6), Vector3(15.2, 0.0, 0.5), Vector3(14.5, 0.0, -5.8),
		Vector3(8.5, 0.0, -1.8), Vector3(6.8, 0.0, -15.2), Vector3(11.2, 0.0, -17.0),
		Vector3(-6.2, 0.0, 12.2), Vector3(-5.5, 0.0, 16.4), Vector3(6.0, 0.0, 12.5),
		Vector3(5.8, 0.0, 16.2), Vector3(-3.8, 0.0, -18.5), Vector3(4.2, 0.0, -18.2),
		Vector3(16.8, 0.0, -10.5)
	]
	for idx in range(spots.size()):
		var base_p: Vector3 = spots[idx]
		for k in range(3):
			var off := Vector3(cos(float(idx + k) * 2.1) * 0.45, 0.0, sin(float(idx + k) * 1.7) * 0.45)
			var stem := MeshInstance3D.new()
			var sm := CylinderMesh.new()
			sm.top_radius = 0.025
			sm.bottom_radius = 0.03
			sm.height = 0.22
			stem.mesh = sm
			stem.position = base_p + off + Vector3(0.0, 0.11, 0.0)
			stem.material_override = stem_mat
			flower_root.add_child(stem)

			var head := MeshInstance3D.new()
			var hm := SphereMesh.new()
			hm.radius = 0.095
			hm.height = 0.14
			head.mesh = hm
			head.position = base_p + off + Vector3(0.0, 0.24, 0.0)
			head.material_override = mats[(idx + k) % mats.size()]
			flower_root.add_child(head)

static func _build_fountain_fallback(parent: Node3D, pos: Vector3) -> void:
	var base := MeshInstance3D.new()
	var b_mesh := CylinderMesh.new()
	b_mesh.top_radius = 1.85
	b_mesh.bottom_radius = 2.05
	b_mesh.height = 0.55
	base.mesh = b_mesh
	base.position = pos + Vector3(0.0, 0.30, 0.0)
	base.material_override = make_mat(Color(0.86, 0.85, 0.88), 0.5)
	parent.add_child(base)

static func _build_astral_tree_fallback(parent: Node3D, pos: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var t_mesh := CylinderMesh.new()
	t_mesh.top_radius = 0.42
	t_mesh.bottom_radius = 0.72
	t_mesh.height = 3.6
	trunk.mesh = t_mesh
	trunk.position = pos + Vector3(0.0, 2.0, 0.0)
	trunk.material_override = make_mat(Color(0.54, 0.40, 0.28), 0.85)
	parent.add_child(trunk)

static func _build_eastern_corner(parent: Node3D) -> void:
	# 朱色の太鼓橋・明神鳥居・東方の社
	_place_glb(parent, "res://assets/models/env_bridge.glb", Vector3(9.0, 0.0, -5.0), 25.0, 0.95)
	_place_glb(parent, "res://assets/models/env_torii.glb", Vector3(12.0, 0.0, -8.5), -145.0, 1.0)
	_place_glb(parent, "res://assets/models/env_shrine.glb", Vector3(14.5, 0.0, -13.5), -145.0, 1.05)

	# 社と鳥居を彩る桜並木 (4本)
	var sakura_spots: Array = [
		[Vector3(16.2, 0.0, -7.8), 15.0, 1.05],
		[Vector3(9.4, 0.0, -10.8), -30.0, 0.92],
		[Vector3(18.5, 0.0, -12.5), 40.0, 1.12],
		[Vector3(11.6, 0.0, -15.6), -60.0, 0.96]
	]
	for sp in sakura_spots:
		_place_glb(parent, "res://assets/models/env_tree_sakura.glb", sp[0], float(sp[1]), float(sp[2]))

	_build_signpost(parent, Vector3(10.6, 0.0, -6.2), "🌸 東方の桜の社（侍・忍者・陰陽師）")

static func _build_tree(parent: Node3D, pos: Vector3, label_text: String) -> void:
	var oak := _place_glb(parent, "res://assets/models/env_tree_oak.glb", pos, randf_range(0.0, 360.0), 1.05)
	if oak == null:
		var trunk := MeshInstance3D.new()
		var t_mesh := CylinderMesh.new()
		t_mesh.top_radius = 0.28
		t_mesh.bottom_radius = 0.38
		t_mesh.height = 1.8
		trunk.mesh = t_mesh
		trunk.position = pos + Vector3(0.0, 0.9, 0.0)
		trunk.material_override = make_mat(Color(0.46, 0.30, 0.16), 0.9)
		parent.add_child(trunk)

	var lbl := Label3D.new()
	lbl.text = "🌲 " + label_text
	lbl.position = pos + Vector3(0.0, 4.3, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26
	lbl.outline_size = 8
	lbl.modulate = Color(0.85, 1.0, 0.85)
	parent.add_child(lbl)

static func _build_ore_rock(parent: Node3D, pos: Vector3, label_text: String) -> void:
	var rock := MeshInstance3D.new()
	var r_mesh := SphereMesh.new()
	r_mesh.radius = 1.0
	r_mesh.height = 1.5
	rock.mesh = r_mesh
	rock.position = pos + Vector3(0.0, 0.65, 0.0)
	rock.material_override = make_mat(Color(0.42, 0.42, 0.46), 0.85)
	parent.add_child(rock)

	for i in range(3):
		var crystal := MeshInstance3D.new()
		var c_mesh := BoxMesh.new()
		c_mesh.size = Vector3(0.35, 0.75, 0.35)
		crystal.mesh = c_mesh
		crystal.position = pos + Vector3(-0.35 + float(i) * 0.35, 1.15, -0.1 + float(i % 2) * 0.25)
		crystal.rotation_degrees = Vector3(15.0 * float(i - 1), 25.0 * float(i), -12.0)
		crystal.material_override = make_mat(Color(0.95, 0.55, 0.20), 0.25, Color(0.45, 0.20, 0.05))
		parent.add_child(crystal)

	var lbl := Label3D.new()
	lbl.text = "⛏ " + label_text
	lbl.position = pos + Vector3(0.0, 2.2, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.88, 0.65)
	parent.add_child(lbl)

static func _build_fishing_pond(parent: Node3D, pos: Vector3) -> void:
	var rim := MeshInstance3D.new()
	var r_mesh := CylinderMesh.new()
	r_mesh.top_radius = 4.6
	r_mesh.bottom_radius = 4.8
	r_mesh.height = 0.16
	rim.mesh = r_mesh
	rim.position = pos + Vector3(0.0, 0.08, 0.0)
	rim.material_override = make_mat(Color(0.62, 0.58, 0.50), 0.9)
	parent.add_child(rim)

	var water := MeshInstance3D.new()
	var w_mesh := CylinderMesh.new()
	w_mesh.top_radius = 4.2
	w_mesh.bottom_radius = 4.2
	w_mesh.height = 0.18
	water.mesh = w_mesh
	water.position = pos + Vector3(0.0, 0.1, 0.0)
	water.material_override = make_mat(Color(0.18, 0.62, 0.90), 0.1, Color(0.04, 0.15, 0.28), 0.88)
	parent.add_child(water)

	var dock := MeshInstance3D.new()
	var d_mesh := BoxMesh.new()
	d_mesh.size = Vector3(1.8, 0.18, 3.2)
	dock.mesh = d_mesh
	dock.position = pos + Vector3(0.0, 0.22, -3.2)
	dock.material_override = make_mat(Color(0.55, 0.37, 0.20), 0.85)
	parent.add_child(dock)

	# 桟橋の左右に浮かぶ木製の小舟 (env_boat.glb ×2)
	_place_glb(parent, "res://assets/models/env_boat.glb", pos + Vector3(2.15, 0.04, -0.7), 28.0, 0.95)
	_place_glb(parent, "res://assets/models/env_boat.glb", pos + Vector3(-2.35, 0.04, 0.9), -38.0, 0.88)

	# 池の縁に浮かぶ睡蓮の葉
	var lily_mat := make_mat(Color(0.24, 0.68, 0.30), 0.72)
	var lilies: Array = [
		[Vector3(-1.8, 0.20, -1.9), 0.42],
		[Vector3(-2.5, 0.20, -1.2), 0.32],
		[Vector3(1.5, 0.20, 1.9), 0.40],
		[Vector3(2.3, 0.20, 1.4), 0.30],
		[Vector3(-0.9, 0.20, 2.7), 0.36]
	]
	for ll in lilies:
		var pad := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = float(ll[1])
		pm.bottom_radius = float(ll[1])
		pm.height = 0.03
		pad.mesh = pm
		pad.position = pos + ll[0]
		pad.material_override = lily_mat
		parent.add_child(pad)

static func _build_farm_and_house(parent: Node3D, pos: Vector3) -> void:
	# 赤屋根の西洋ハーフティンバーコテージ (env_house_west.glb)
	_place_glb(parent, "res://assets/models/env_house_west.glb", pos, 145.0, 1.0)

	# 畑プランター（農業エリア）
	for row in range(2):
		for col in range(3):
			var soil := MeshInstance3D.new()
			var s_mesh := BoxMesh.new()
			s_mesh.size = Vector3(1.2, 0.2, 1.2)
			soil.mesh = s_mesh
			var spos := pos + Vector3(-1.4 + float(col) * 1.4, 0.1, 3.6 + float(row) * 1.4)
			soil.position = spos
			soil.material_override = make_mat(Color(0.40, 0.26, 0.14), 0.95)
			parent.add_child(soil)

			var sprout := MeshInstance3D.new()
			var sp_mesh := SphereMesh.new()
			sp_mesh.radius = 0.28
			sp_mesh.height = 0.55
			sprout.mesh = sp_mesh
			sprout.position = spos + Vector3(0.0, 0.35, 0.0)
			sprout.material_override = make_mat(Color(0.30, 0.78, 0.25), 0.7)
			parent.add_child(sprout)

	_build_signpost(parent, pos + Vector3(2.9, 0.0, 3.0), "🏡 ハウジング＆農園区画")

static func _build_signpost(parent: Node3D, pos: Vector3, text: String) -> void:
	var post := MeshInstance3D.new()
	var p_mesh := CylinderMesh.new()
	p_mesh.top_radius = 0.08
	p_mesh.bottom_radius = 0.08
	p_mesh.height = 1.1
	post.mesh = p_mesh
	post.position = pos + Vector3(0.0, 0.55, 0.0)
	post.material_override = make_mat(Color(0.48, 0.32, 0.18), 0.9)
	parent.add_child(post)

	var board := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(1.2, 0.55, 0.12)
	board.mesh = b_mesh
	board.position = pos + Vector3(0.0, 1.1, 0.0)
	board.material_override = make_mat(Color(0.66, 0.48, 0.28), 0.85)
	parent.add_child(board)

	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos + Vector3(0.0, 1.75, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.96, 0.82)
	parent.add_child(lbl)
