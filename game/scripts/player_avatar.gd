class_name PlayerAvatar
extends Node3D
## コンセプトアート準拠：2.5〜3頭身フル3Dモジュラーキャラクター
## 関節アニメーション（走る・ジャンプ・忍び歩き・斬撃スイング）＋ Blender製GLB武器/盾/鞘/魔法帽を統合！

static var _glb_cache: Dictionary = {}

var peer_id: int = 1
var player_name: String = "Player"
var current_job: String = "warrior"
var level: int = 1
var hp: int = 165
var max_hp: int = 165
var equipped_weapon: String = "iron_sword"

var target_pos: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var is_crouching: bool = false
var is_local: bool = false

var _visual_pivot: Node3D
var _ground_ring: MeshInstance3D
var _torso_pivot: Node3D
var _head_pivot: Node3D
var _left_arm_pivot: Node3D
var _right_arm_pivot: Node3D
var _left_leg_pivot: Node3D
var _right_leg_pivot: Node3D

var _tunic_mesh: MeshInstance3D
var _skirt_mesh: MeshInstance3D
var _chest_armor_node: Node3D
var _cape_pivot: Node3D
var _cape_mesh: MeshInstance3D
var _pouch_node: Node3D
var _saya_socket: Node3D
var _hair_root: Node3D
var _left_sleeve: MeshInstance3D
var _right_sleeve: MeshInstance3D
var _left_boot: MeshInstance3D
var _right_boot: MeshInstance3D
var _left_iris: MeshInstance3D
var _right_iris: MeshInstance3D

var _hand_socket: Node3D
var _offhand_socket: Node3D
var _weapon_node: Node3D
var _offhand_node: Node3D

var _name_label: Label3D
var _hp_label: Label3D
var _chat_label: Label3D
var _chat_timer: float = 0.0
var _walk_phase: float = 0.0
var _swing_timer: float = 0.0
var _land_squash_timer: float = 0.0
var _was_airborne: bool = false

## HDモデル自動差し替えスロット（game/assets/models/hd/player_<job>.glb があれば優先表示！）
var _hd_model_root: Node3D = null
var _hd_anim_player: AnimationPlayer = null
var _hd_loaded_job: String = ""
var _using_hd_model: bool = false

static func instantiate_glb(res_path: String) -> Node3D:
	if not _glb_cache.has(res_path):
		if ResourceLoader.exists(res_path):
			_glb_cache[res_path] = load(res_path)
		else:
			_glb_cache[res_path] = null
	var scene: PackedScene = _glb_cache[res_path]
	if scene != null:
		var inst := scene.instantiate()
		if inst is Node3D:
			return inst as Node3D
	return null

## どんなサイズ・原点のAI製 .glb でも地面 y=0 に立ち狙った身長へ自動正規化するヘルパー
static func normalize_glb_to_height(model_root: Node3D, target_height: float) -> void:
	if model_root == null:
		return
	var state := {"has": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_accumulate_aabb(model_root, Transform3D.IDENTITY, state)
	if not bool(state["has"]):
		return
	var min_v: Vector3 = state["min"]
	var max_v: Vector3 = state["max"]
	var size_y: float = maxf(0.001, max_v.y - min_v.y)
	var s: float = target_height / size_y
	model_root.scale = Vector3.ONE * s
	model_root.position.y = -min_v.y * s

static func _accumulate_aabb(node: Node, parent_xform: Transform3D, state: Dictionary) -> void:
	var cur_xform := parent_xform
	if node is Node3D and node.get_parent() != null and parent_xform != Transform3D.IDENTITY:
		cur_xform = parent_xform * (node as Node3D).transform
	elif node is Node3D and parent_xform == Transform3D.IDENTITY and not state["has"]:
		cur_xform = Transform3D.IDENTITY

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			for i in range(8):
				var corner := cur_xform * aabb.get_endpoint(i)
				if not bool(state["has"]):
					state["has"] = true
					state["min"] = corner
					state["max"] = corner
				else:
					state["min"] = (state["min"] as Vector3).min(corner)
					state["max"] = (state["max"] as Vector3).max(corner)

	for child in node.get_children():
		var child_xform := cur_xform
		if child is Node3D:
			child_xform = cur_xform * (child as Node3D).transform
		_accumulate_aabb_child(child, child_xform, state)

static func _accumulate_aabb_child(node: Node, cur_xform: Transform3D, state: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			for i in range(8):
				var corner := cur_xform * aabb.get_endpoint(i)
				if not bool(state["has"]):
					state["has"] = true
					state["min"] = corner
					state["max"] = corner
				else:
					state["min"] = (state["min"] as Vector3).min(corner)
					state["max"] = (state["max"] as Vector3).max(corner)
	for child in node.get_children():
		var child_xform := cur_xform
		if child is Node3D:
			child_xform = cur_xform * (child as Node3D).transform
		_accumulate_aabb_child(child, child_xform, state)

static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _ready() -> void:
	_build_character_rig()
	_refresh_appearance()

func setup(p_peer_id: int, p_name: String, p_job: String, p_level: int, p_weapon: String, p_pos: Vector3, p_is_local: bool) -> void:
	peer_id = p_peer_id
	player_name = p_name
	current_job = p_job
	level = p_level
	equipped_weapon = p_weapon
	position = p_pos
	target_pos = p_pos
	is_local = p_is_local
	var jdata: Dictionary = GameData.JOBS.get(current_job, GameData.JOBS["warrior"])
	max_hp = int(jdata["max_hp"]) + (level - 1) * 20
	hp = max_hp
	if is_inside_tree():
		_refresh_appearance()

func _build_character_rig() -> void:
	var skin_mat := WorldBuilder.make_mat(Color(1.0, 0.86, 0.75), 0.68)
	var belt_mat := WorldBuilder.make_mat(Color(0.38, 0.23, 0.13), 0.80)
	var gold_mat := WorldBuilder.make_mat(Color(0.95, 0.78, 0.25), 0.30)

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	add_child(_visual_pivot)

	# 足元リング（ジャンプ中も地面に残る影ガイド）
	_ground_ring = MeshInstance3D.new()
	var r_mesh := CylinderMesh.new()
	r_mesh.top_radius = 0.58
	r_mesh.bottom_radius = 0.58
	r_mesh.height = 0.03
	_ground_ring.mesh = r_mesh
	_ground_ring.position = Vector3(0.0, 0.02, 0.0)
	_ground_ring.material_override = WorldBuilder.make_mat(
		Color(1.0, 0.88, 0.25) if is_local else Color(0.25, 0.85, 1.0),
		0.4,
		Color(0.3, 0.25, 0.05) if is_local else Color.BLACK,
		0.65
	)
	add_child(_ground_ring)

	# ================== 両脚（2.5〜3頭身の可愛いブーツ/草履） ==================
	_left_leg_pivot = Node3D.new()
	_left_leg_pivot.position = Vector3(-0.15, 0.40, 0.0)
	_visual_pivot.add_child(_left_leg_pivot)
	_left_boot = _build_leg_mesh(_left_leg_pivot)

	_right_leg_pivot = Node3D.new()
	_right_leg_pivot.position = Vector3(0.15, 0.40, 0.0)
	_visual_pivot.add_child(_right_leg_pivot)
	_right_boot = _build_leg_mesh(_right_leg_pivot)

	# ================== 胴体（TorsoPivot: 股関節高さ y=0.40） ==================
	_torso_pivot = Node3D.new()
	_torso_pivot.position = Vector3(0.0, 0.40, 0.0)
	_visual_pivot.add_child(_torso_pivot)

	# メイン衣装（胴）
	_tunic_mesh = MeshInstance3D.new()
	var body_m := CylinderMesh.new()
	body_m.top_radius = 0.25
	body_m.bottom_radius = 0.31
	body_m.height = 0.54
	_tunic_mesh.mesh = body_m
	_tunic_mesh.position = Vector3(0.0, 0.27, 0.0)
	_torso_pivot.add_child(_tunic_mesh)

	# 袴・ローブの裾フレア
	_skirt_mesh = MeshInstance3D.new()
	var sk_m := CylinderMesh.new()
	sk_m.top_radius = 0.29
	sk_m.bottom_radius = 0.39
	sk_m.height = 0.32
	_skirt_mesh.mesh = sk_m
	_skirt_mesh.position = Vector3(0.0, 0.08, 0.0)
	_torso_pivot.add_child(_skirt_mesh)

	# ベルト＆金バックル
	var belt := MeshInstance3D.new()
	var blt_m := CylinderMesh.new()
	blt_m.top_radius = 0.305
	blt_m.bottom_radius = 0.315
	blt_m.height = 0.08
	belt.mesh = blt_m
	belt.position = Vector3(0.0, 0.18, 0.0)
	belt.material_override = belt_mat
	_torso_pivot.add_child(belt)

	var buckle := MeshInstance3D.new()
	var bk_m := BoxMesh.new()
	bk_m.size = Vector3(0.11, 0.09, 0.05)
	buckle.mesh = bk_m
	buckle.position = Vector3(0.0, 0.18, -0.30)
	buckle.material_override = gold_mat
	_torso_pivot.add_child(buckle)

	# 剣士・重騎士用の銀の胸当て＆肩鎧
	_chest_armor_node = Node3D.new()
	_torso_pivot.add_child(_chest_armor_node)
	var plate := MeshInstance3D.new()
	var pl_m := CylinderMesh.new()
	pl_m.top_radius = 0.265
	pl_m.bottom_radius = 0.285
	pl_m.height = 0.30
	plate.mesh = pl_m
	plate.position = Vector3(0.0, 0.35, 0.0)
	plate.material_override = WorldBuilder.make_mat(Color(0.78, 0.81, 0.86), 0.28)
	_chest_armor_node.add_child(plate)

	for sx in [-1.0, 1.0]:
		var pauldron := MeshInstance3D.new()
		var pd_m := SphereMesh.new()
		pd_m.radius = 0.14
		pd_m.height = 0.22
		pauldron.mesh = pd_m
		pauldron.position = Vector3(0.30 * float(sx), 0.48, 0.0)
		pauldron.material_override = plate.material_override
		_chest_armor_node.add_child(pauldron)

	# マント（走るとなびくピボット付き！）
	_cape_pivot = Node3D.new()
	_cape_pivot.position = Vector3(0.0, 0.50, 0.22)
	_torso_pivot.add_child(_cape_pivot)

	_cape_mesh = MeshInstance3D.new()
	var cape_m := BoxMesh.new()
	cape_m.size = Vector3(0.64, 0.68, 0.06)
	_cape_mesh.mesh = cape_m
	_cape_mesh.position = Vector3(0.0, -0.30, 0.06)
	_cape_mesh.rotation_degrees.x = 14.0
	_cape_pivot.add_child(_cape_mesh)

	# 魔法使い等の革ポーチ
	_pouch_node = Node3D.new()
	_torso_pivot.add_child(_pouch_node)
	var bag := MeshInstance3D.new()
	var bg_m := BoxMesh.new()
	bg_m.size = Vector3(0.18, 0.16, 0.11)
	bag.mesh = bg_m
	bag.position = Vector3(-0.28, 0.12, -0.14)
	bag.rotation_degrees.y = 25.0
	bag.material_override = WorldBuilder.make_mat(Color(0.54, 0.34, 0.18), 0.78)
	_pouch_node.add_child(bag)

	# 侍の腰の黒い鞘ソケット
	_saya_socket = Node3D.new()
	_saya_socket.position = Vector3(-0.28, 0.18, 0.05)
	_saya_socket.rotation_degrees = Vector3(52.0, -12.0, 15.0)
	_torso_pivot.add_child(_saya_socket)
	var saya_glb := instantiate_glb("res://assets/models/prop_saya.glb")
	if saya_glb != null:
		saya_glb.scale = Vector3.ONE * 0.85
		_saya_socket.add_child(saya_glb)

	# ================== 両腕（肩関節ピボット） ==================
	_left_arm_pivot = Node3D.new()
	_left_arm_pivot.position = Vector3(-0.32, 0.46, 0.0)
	_torso_pivot.add_child(_left_arm_pivot)
	var l_res := _build_arm_mesh(_left_arm_pivot, skin_mat)
	_left_sleeve = l_res[0]
	_offhand_socket = l_res[1]

	_right_arm_pivot = Node3D.new()
	_right_arm_pivot.position = Vector3(0.32, 0.46, 0.0)
	_torso_pivot.add_child(_right_arm_pivot)
	var r_res := _build_arm_mesh(_right_arm_pivot, skin_mat)
	_right_sleeve = r_res[0]
	_hand_socket = r_res[1]

	# ================== 大きな可愛い頭部（2.5〜3頭身の核！） ==================
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.56, 0.0)
	_torso_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var head_m := SphereMesh.new()
	head_m.radius = 0.37
	head_m.height = 0.70
	head.mesh = head_m
	head.position = Vector3(0.0, 0.33, 0.0)
	head.material_override = skin_mat
	_head_pivot.add_child(head)

	# 左右の可愛い耳
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.075
		em.height = 0.14
		ear.mesh = em
		ear.position = Vector3(0.35 * float(sx), 0.32, 0.02)
		ear.material_override = skin_mat
		_head_pivot.add_child(ear)

	# 表情豊かな瞳（黒目＋カラー虹彩＋白ハイライト球）
	var eye_dark := WorldBuilder.make_mat(Color(0.10, 0.09, 0.12), 0.2)
	var eye_hi := WorldBuilder.make_mat(Color.WHITE, 0.1, Color.WHITE)
	for idx in range(2):
		var sx: float = -1.0 if idx == 0 else 1.0
		var eye_base := MeshInstance3D.new()
		var ebm := SphereMesh.new()
		ebm.radius = 0.068
		ebm.height = 0.15
		eye_base.mesh = ebm
		eye_base.scale = Vector3(0.95, 1.15, 0.45)
		eye_base.position = Vector3(0.135 * sx, 0.31, -0.335)
		eye_base.material_override = eye_dark
		_head_pivot.add_child(eye_base)

		var iris := MeshInstance3D.new()
		var irm := SphereMesh.new()
		irm.radius = 0.048
		irm.height = 0.09
		iris.mesh = irm
		iris.scale = Vector3(1.0, 1.0, 0.45)
		iris.position = Vector3(0.135 * sx, 0.295, -0.352)
		_head_pivot.add_child(iris)
		if idx == 0:
			_left_iris = iris
		else:
			_right_iris = iris

		var hi := MeshInstance3D.new()
		var him := SphereMesh.new()
		him.radius = 0.024
		him.height = 0.048
		hi.mesh = him
		hi.position = Vector3(0.118 * sx, 0.34, -0.362)
		hi.material_override = eye_hi
		_head_pivot.add_child(hi)

	# 髪型・帽子・鉢巻コンテナ
	_hair_root = Node3D.new()
	_head_pivot.add_child(_hair_root)

	# ================== 頭上UIラベル ==================
	_name_label = Label3D.new()
	_name_label.position = Vector3(0.0, 2.28, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 28
	_name_label.outline_size = 9
	add_child(_name_label)

	_hp_label = Label3D.new()
	_hp_label.position = Vector3(0.0, 2.00, 0.0)
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.font_size = 22
	_hp_label.outline_size = 7
	_hp_label.modulate = Color(0.45, 1.0, 0.45)
	add_child(_hp_label)

	_chat_label = Label3D.new()
	_chat_label.position = Vector3(0.0, 2.72, 0.0)
	_chat_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_chat_label.font_size = 30
	_chat_label.outline_size = 10
	_chat_label.modulate = Color(1.0, 0.98, 0.75)
	_chat_label.visible = false
	add_child(_chat_label)

func _build_leg_mesh(leg_pivot: Node3D) -> MeshInstance3D:
	var boot := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.105
	bm.height = 0.38
	boot.mesh = bm
	boot.position = Vector3(0.0, -0.20, 0.0)
	leg_pivot.add_child(boot)

	var toe := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.18, 0.11, 0.24)
	toe.mesh = tm
	toe.position = Vector3(0.0, -0.34, -0.05)
	toe.material_override = WorldBuilder.make_mat(Color(0.36, 0.22, 0.13), 0.82)
	leg_pivot.add_child(toe)
	return boot

func _build_arm_mesh(arm_pivot: Node3D, skin_mat: StandardMaterial3D) -> Array:
	var sleeve := MeshInstance3D.new()
	var sm := CapsuleMesh.new()
	sm.radius = 0.095
	sm.height = 0.34
	sleeve.mesh = sm
	sleeve.position = Vector3(0.0, -0.14, 0.0)
	arm_pivot.add_child(sleeve)

	var hand := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.088
	hm.height = 0.176
	hand.mesh = hm
	hand.position = Vector3(0.0, -0.31, -0.02)
	hand.material_override = skin_mat
	arm_pivot.add_child(hand)

	var sock := Node3D.new()
	sock.position = Vector3(0.0, -0.31, -0.06)
	arm_pivot.add_child(sock)
	return [sleeve, sock]

func _refresh_appearance() -> void:
	if _tunic_mesh == null:
		return

	# 1. HD全身3Dモデル（game/assets/models/hd/player_<job>.glb）があれば自動で最優先表示！
	var hd_path := "res://assets/models/hd/player_%s.glb" % current_job
	if ResourceLoader.exists(hd_path):
		if _hd_loaded_job != current_job or _hd_model_root == null:
			if _hd_model_root != null:
				_hd_model_root.queue_free()
				_hd_model_root = null
				_hd_anim_player = null
			_hd_model_root = instantiate_glb(hd_path)
			if _hd_model_root != null:
				normalize_glb_to_height(_hd_model_root, 1.68)
				_visual_pivot.add_child(_hd_model_root)
				_hd_anim_player = _find_animation_player(_hd_model_root)
				_hd_loaded_job = current_job
		_using_hd_model = (_hd_model_root != null)
	else:
		if _hd_model_root != null:
			_hd_model_root.queue_free()
			_hd_model_root = null
			_hd_anim_player = null
			_hd_loaded_job = ""
		_using_hd_model = false

	# HDモデル表示時はモジュラー積み木パーツを隠す
	_torso_pivot.visible = not _using_hd_model
	_left_leg_pivot.visible = not _using_hd_model
	_right_leg_pivot.visible = not _using_hd_model
	if _using_hd_model:
		_update_overhead_labels()
		return

	var jdata: Dictionary = GameData.JOBS.get(current_job, GameData.JOBS["warrior"])
	var col: Color = jdata["color"]
	var cat: String = str(jdata.get("category", "classic"))

	# コンセプトアート準拠の衣装カラーリング！
	var body_col: Color = col
	var cape_col: Color = col.darkened(0.22)
	if current_job == "samurai":
		# 侍はイラスト通りの渋い黒羽織袴！
		body_col = Color(0.18, 0.18, 0.21)
	elif current_job == "mage":
		# 魔法使いはイラスト通りのロイヤルブルーローブ！
		body_col = Color(0.24, 0.31, 0.68)
		cape_col = Color(0.20, 0.26, 0.58)
	elif current_job == "warrior":
		body_col = Color(0.46, 0.30, 0.18)
		cape_col = Color(0.84, 0.20, 0.18)

	var body_mat := WorldBuilder.make_mat(body_col, 0.70)
	_tunic_mesh.material_override = body_mat
	_skirt_mesh.material_override = body_mat
	_left_sleeve.material_override = body_mat
	_right_sleeve.material_override = body_mat
	_cape_mesh.material_override = WorldBuilder.make_mat(cape_col, 0.75)

	var boot_col := Color(0.92, 0.92, 0.95) if cat == "eastern" else Color(0.42, 0.26, 0.15)
	var boot_mat := WorldBuilder.make_mat(boot_col, 0.80)
	_left_boot.material_override = boot_mat
	_right_boot.material_override = boot_mat

	# 職業別の鎧・マント・鞘・ポーチ表示切替
	_chest_armor_node.visible = (current_job in ["warrior", "paladin", "blacksmith"])
	_cape_pivot.visible = (current_job in ["warrior", "paladin", "mage", "priest", "summoner", "rogue", "onmyoji"])
	_saya_socket.visible = (current_job in ["samurai", "ninja"])
	_pouch_node.visible = (current_job in ["mage", "alchemist", "archer", "farmer", "angler", "chef", "rogue"])

	# 瞳の虹彩カラー（魔法・聖光・魔導系＝水色、侍・剣士・生活系＝温かみのある琥珀ブラウン）
	var iris_col := Color(0.22, 0.68, 0.98) if current_job in ["mage", "summoner", "priest", "magitech", "onmyoji"] else Color(0.48, 0.28, 0.14)
	var iris_mat := WorldBuilder.make_mat(iris_col, 0.25, iris_col * 0.25)
	_left_iris.material_override = iris_mat
	_right_iris.material_override = iris_mat

	_rebuild_hair_and_headgear()
	_rebuild_weapon_and_offhand()
	_update_overhead_labels()

func _rebuild_hair_and_headgear() -> void:
	for c in _hair_root.get_children():
		c.queue_free()

	# 全16職業それぞれの髪色設定
	var hair_col := Color(0.66, 0.42, 0.22) # 茶髪（剣士・弓使い・生活系等）
	if current_job in ["mage", "summoner"]:
		hair_col = Color(0.86, 0.90, 0.96) # 銀白髪
	elif current_job in ["samurai", "ninja", "onmyoji", "rogue"]:
		hair_col = Color(0.16, 0.15, 0.18) # 黒髪
	elif current_job in ["priest", "paladin"]:
		hair_col = Color(0.92, 0.78, 0.42) # 金髪
	elif current_job in ["magitech", "blacksmith", "alchemist"]:
		hair_col = Color(0.56, 0.30, 0.18) # 栗髪
	var hair_mat := WorldBuilder.make_mat(hair_col, 0.72)

	# ベース頭髪キャップ
	var cap := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.392
	cm.height = 0.66
	cap.mesh = cm
	cap.position = Vector3(0.0, 0.38, 0.03)
	cap.material_override = hair_mat
	_hair_root.add_child(cap)

	# 前髪の立体房
	for bx in [-0.16, 0.0, 0.16]:
		var bang := MeshInstance3D.new()
		bang.mesh = ConeMesh_or_Prism(0.13, 0.22, 0.09)
		bang.position = Vector3(float(bx), 0.50, -0.33)
		bang.rotation_degrees = Vector3(165.0, float(bx) * -45.0, 0.0)
		bang.material_override = hair_mat
		_hair_root.add_child(bang)

	# 職業別の専用3D頭装備（Blender生成GLB）＆髪型切替
	if current_job in ["samurai", "ninja"]:
		# 侍・忍者：ちょんまげ＋鉢巻（侍＝白、忍者＝濃紺）＆後ろリボン
		var topknot := MeshInstance3D.new()
		var tkm := SphereMesh.new()
		tkm.radius = 0.14
		tkm.height = 0.28
		topknot.mesh = tkm
		topknot.position = Vector3(0.0, 0.76, 0.10)
		topknot.rotation_degrees.x = -25.0
		topknot.material_override = hair_mat
		_hair_root.add_child(topknot)

		var band_col := Color(0.96, 0.96, 0.98) if current_job == "samurai" else Color(0.16, 0.22, 0.42)
		var band_mat := WorldBuilder.make_mat(band_col, 0.65)
		var hband := MeshInstance3D.new()
		var hbm := CylinderMesh.new()
		hbm.top_radius = 0.388
		hbm.bottom_radius = 0.392
		hbm.height = 0.10
		hband.mesh = hbm
		hband.position = Vector3(0.0, 0.46, 0.01)
		hband.material_override = band_mat
		_hair_root.add_child(hband)

		for side in [-1.0, 1.0]:
			var tail := MeshInstance3D.new()
			var tlm := BoxMesh.new()
			tlm.size = Vector3(0.07, 0.26, 0.03)
			tail.mesh = tlm
			tail.position = Vector3(0.08 * float(side), 0.36, 0.42)
			tail.rotation_degrees = Vector3(25.0, 0.0, 18.0 * float(side))
			tail.material_override = band_mat
			_hair_root.add_child(tail)
		return

	var hat_glb_path: String = ""
	var hat_pos := Vector3(0.0, 0.56, 0.02)
	var hat_scale: float = 0.95
	match current_job:
		"mage", "summoner":
			hat_glb_path = "res://assets/models/hat_wizard.glb"
		"archer", "rogue":
			hat_glb_path = "res://assets/models/hat_ranger.glb"
			hat_pos = Vector3(0.0, 0.55, 0.02)
			hat_scale = 0.96
		"paladin":
			hat_glb_path = "res://assets/models/hat_paladin_helm.glb"
			hat_pos = Vector3(0.0, 0.40, 0.01)
			hat_scale = 0.98
		"priest":
			hat_glb_path = "res://assets/models/hat_circlet.glb"
			hat_pos = Vector3(0.0, 0.49, 0.02)
			hat_scale = 0.98
		"onmyoji":
			hat_glb_path = "res://assets/models/hat_eboshi.glb"
			hat_pos = Vector3(0.0, 0.56, 0.02)
			hat_scale = 0.96
		"magitech", "blacksmith", "alchemist":
			hat_glb_path = "res://assets/models/hat_goggles.glb"
			hat_pos = Vector3(0.0, 0.50, 0.01)
			hat_scale = 1.0
		"chef":
			hat_glb_path = "res://assets/models/hat_chef.glb"
			hat_pos = Vector3(0.0, 0.54, 0.02)
			hat_scale = 0.98
		"farmer", "angler":
			hat_glb_path = "res://assets/models/hat_straw.glb"
			hat_pos = Vector3(0.0, 0.54, 0.02)
			hat_scale = 0.98

	if not hat_glb_path.is_empty():
		var hat_glb := instantiate_glb(hat_glb_path)
		if hat_glb != null:
			hat_glb.position = hat_pos
			hat_glb.scale = Vector3.ONE * hat_scale
			_hair_root.add_child(hat_glb)
			return

	# 剣士（warrior）等：コンセプトアート通りの元気なツンツンハネ毛！
	var spikes: Array = [
		[Vector3(0.0, 0.72, -0.04), Vector3(-20, 0, 0)],
		[Vector3(-0.22, 0.66, 0.0), Vector3(-10, 0, 35)],
		[Vector3(0.22, 0.66, 0.0), Vector3(-10, 0, -35)]
	]
	for sp in spikes:
		var tuft := MeshInstance3D.new()
		tuft.mesh = ConeMesh_or_Prism(0.14, 0.24, 0.12)
		tuft.position = sp[0]
		tuft.rotation_degrees = sp[1]
		tuft.material_override = hair_mat
		_hair_root.add_child(tuft)

func ConeMesh_or_Prism(w: float, h: float, d: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.01
	m.bottom_radius = w * 0.65
	m.height = h
	m.radial_segments = 6
	return m

func _rebuild_weapon_and_offhand() -> void:
	if _weapon_node != null:
		_weapon_node.queue_free()
		_weapon_node = null
	if _offhand_node != null:
		_offhand_node.queue_free()
		_offhand_node = null

	_weapon_node = Node3D.new()
	_hand_socket.add_child(_weapon_node)

	_offhand_node = Node3D.new()
	_offhand_socket.add_child(_offhand_node)

	var wdata: Dictionary = GameData.WEAPONS.get(equipped_weapon, GameData.WEAPONS["iron_sword"])
	var wtype: String = str(wdata.get("type", "sword"))
	var wcol: Color = wdata.get("color", Color.LIGHT_GRAY)

	# 1. Blender製 高精細GLB武器の全16職業ロード対応
	var loaded_glb: Node3D = null
	if equipped_weapon == "flame_blade":
		loaded_glb = instantiate_glb("res://assets/models/weapon_flame_blade.glb")
		if loaded_glb != null:
			loaded_glb.scale = Vector3.ONE * 1.0
			loaded_glb.rotation_degrees.x = -55.0
			_weapon_node.add_child(loaded_glb)
	else:
		match wtype:
			"sword", "greatsword":
				loaded_glb = instantiate_glb("res://assets/models/weapon_sword.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * (1.22 if wtype == "greatsword" else 0.95)
					loaded_glb.rotation_degrees.x = -55.0
					_weapon_node.add_child(loaded_glb)
			"katana":
				loaded_glb = instantiate_glb("res://assets/models/weapon_katana.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -55.0
					_weapon_node.add_child(loaded_glb)
			"staff":
				loaded_glb = instantiate_glb("res://assets/models/weapon_staff.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -25.0
					_weapon_node.add_child(loaded_glb)
			"scepter":
				loaded_glb = instantiate_glb("res://assets/models/weapon_scepter.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -25.0
					_weapon_node.add_child(loaded_glb)
			"bow":
				loaded_glb = instantiate_glb("res://assets/models/weapon_bow.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					_weapon_node.add_child(loaded_glb)
			"dagger":
				loaded_glb = instantiate_glb("res://assets/models/weapon_dagger.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -52.0
					_weapon_node.add_child(loaded_glb)
				var off_d := instantiate_glb("res://assets/models/weapon_dagger.glb")
				if off_d != null:
					off_d.scale = Vector3.ONE * 0.95
					off_d.rotation_degrees.x = -52.0
					_offhand_node.add_child(off_d)
			"grimoire":
				loaded_glb = instantiate_glb("res://assets/models/weapon_grimoire.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.position = Vector3(0.0, 0.12, -0.14)
					loaded_glb.rotation_degrees.x = -18.0
					_weapon_node.add_child(loaded_glb)
			"hammer":
				loaded_glb = instantiate_glb("res://assets/models/weapon_hammer.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -42.0
					_weapon_node.add_child(loaded_glb)
			"flask":
				loaded_glb = instantiate_glb("res://assets/models/weapon_flask.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.position = Vector3(0.0, 0.08, -0.10)
					_weapon_node.add_child(loaded_glb)
			"fan":
				loaded_glb = instantiate_glb("res://assets/models/weapon_fan.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -25.0
					_weapon_node.add_child(loaded_glb)
			"rifle":
				loaded_glb = instantiate_glb("res://assets/models/weapon_rifle.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.96
					loaded_glb.position = Vector3(0.0, 0.05, -0.10)
					_weapon_node.add_child(loaded_glb)
			"pan":
				loaded_glb = instantiate_glb("res://assets/models/weapon_pan.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					_weapon_node.add_child(loaded_glb)
			"rod":
				loaded_glb = instantiate_glb("res://assets/models/weapon_rod.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -42.0
					_weapon_node.add_child(loaded_glb)
			"pickaxe":
				loaded_glb = instantiate_glb("res://assets/models/weapon_pickaxe.glb")
				if loaded_glb != null:
					loaded_glb.scale = Vector3.ONE * 0.95
					loaded_glb.rotation_degrees.x = -40.0
					_weapon_node.add_child(loaded_glb)

	# 2. 剣士・重騎士の左手にはイラスト通りの『星の紋章の盾 (shield_star.glb)』を装着！
	if current_job in ["warrior", "paladin"]:
		var shield_glb := instantiate_glb("res://assets/models/shield_star.glb")
		if shield_glb != null:
			shield_glb.position = Vector3(-0.08, 0.05, -0.08)
			shield_glb.rotation_degrees.y = -20.0
			shield_glb.scale = Vector3.ONE * (1.15 if current_job == "paladin" else 0.92)
			_offhand_node.add_child(shield_glb)

	if loaded_glb != null:
		return

	# 3. その他12職業の専用武器・道具3Dモデル構築
	var hilt := MeshInstance3D.new()
	var h_mesh := CylinderMesh.new()
	h_mesh.top_radius = 0.04
	h_mesh.bottom_radius = 0.04
	h_mesh.height = 0.38
	hilt.mesh = h_mesh
	hilt.material_override = WorldBuilder.make_mat(Color(0.42, 0.26, 0.14), 0.8)
	_weapon_node.add_child(hilt)

	match wtype:
		"dagger":
			var blade := MeshInstance3D.new()
			var b_mesh := BoxMesh.new()
			b_mesh.size = Vector3(0.07, 0.52, 0.04)
			blade.mesh = b_mesh
			blade.position = Vector3(0.0, 0.32, 0.0)
			blade.material_override = WorldBuilder.make_mat(wcol, 0.2, wcol * 0.3)
			_weapon_node.add_child(blade)
			_weapon_node.rotation_degrees.x = -50.0
			var left_d := MeshInstance3D.new()
			left_d.mesh = b_mesh
			left_d.position = Vector3(0.0, 0.18, -0.1)
			left_d.rotation_degrees.x = -50.0
			left_d.material_override = blade.material_override
			_offhand_node.add_child(left_d)
		"bow":
			hilt.visible = false
			var arc := MeshInstance3D.new()
			var a_mesh := TorusMesh.new()
			a_mesh.inner_radius = 0.38
			a_mesh.outer_radius = 0.46
			arc.mesh = a_mesh
			arc.scale = Vector3(0.55, 1.0, 1.15)
			arc.rotation_degrees = Vector3(0.0, 90.0, 90.0)
			arc.material_override = WorldBuilder.make_mat(wcol, 0.6)
			_weapon_node.add_child(arc)
		"grimoire":
			hilt.visible = false
			var book := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.28, 0.36, 0.08)
			book.mesh = bm
			book.rotation_degrees = Vector3(-25.0, -25.0, 0.0)
			book.material_override = WorldBuilder.make_mat(Color(0.18, 0.38, 0.55), 0.5)
			_weapon_node.add_child(book)
			var spirit := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.18
			sm.height = 0.36
			spirit.mesh = sm
			spirit.position = Vector3(-0.18, 0.60, 0.0)
			spirit.material_override = WorldBuilder.make_mat(wcol, 0.1, wcol * 0.85, 0.88)
			_offhand_node.add_child(spirit)
		"hammer":
			hilt.scale.y = 1.8
			hilt.position.y = 0.22
			var head_h := MeshInstance3D.new()
			var hm := BoxMesh.new()
			hm.size = Vector3(0.28, 0.28, 0.48)
			head_h.mesh = hm
			head_h.position = Vector3(0.0, 0.64, 0.0)
			head_h.material_override = WorldBuilder.make_mat(wcol, 0.3)
			_weapon_node.add_child(head_h)
			_weapon_node.rotation_degrees.x = -40.0
		"flask":
			hilt.visible = false
			var flask := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.17
			fm.height = 0.34
			flask.mesh = fm
			flask.material_override = WorldBuilder.make_mat(wcol, 0.15, wcol * 0.55, 0.85)
			_weapon_node.add_child(flask)
		"fan":
			hilt.visible = false
			var fan := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.42, 0.28, 0.04)
			fan.mesh = fm
			fan.position = Vector3(0.0, 0.18, -0.05)
			fan.material_override = WorldBuilder.make_mat(wcol, 0.35, wcol * 0.45)
			_weapon_node.add_child(fan)
		"rifle":
			hilt.visible = false
			var barrel := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.11, 0.14, 0.95)
			barrel.mesh = bm
			barrel.position = Vector3(0.0, 0.05, -0.32)
			barrel.material_override = WorldBuilder.make_mat(Color(0.28, 0.32, 0.38), 0.35)
			_weapon_node.add_child(barrel)
			var core := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.13, 0.07, 0.42)
			core.mesh = cm
			core.position = Vector3(0.0, 0.09, -0.40)
			core.material_override = WorldBuilder.make_mat(wcol, 0.15, wcol * 0.8)
			_weapon_node.add_child(core)
		"pan":
			hilt.rotation_degrees.x = -80.0
			var pan := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.26
			pm.bottom_radius = 0.24
			pm.height = 0.07
			pan.mesh = pm
			pan.position = Vector3(0.0, 0.06, -0.38)
			pan.material_override = WorldBuilder.make_mat(wcol, 0.4)
			_weapon_node.add_child(pan)
		"rod":
			hilt.scale = Vector3(0.65, 3.0, 0.65)
			hilt.position.y = 0.48
			_weapon_node.rotation_degrees.x = -48.0
		"pickaxe":
			hilt.scale.y = 1.7
			hilt.position.y = 0.22
			var head_pick := MeshInstance3D.new()
			var p_mesh := BoxMesh.new()
			p_mesh.size = Vector3(0.08, 0.11, 0.60)
			head_pick.mesh = p_mesh
			head_pick.position = Vector3(0.0, 0.58, 0.0)
			head_pick.material_override = WorldBuilder.make_mat(wcol, 0.35)
			_weapon_node.add_child(head_pick)
			_weapon_node.rotation_degrees.x = -38.0

func _update_overhead_labels() -> void:
	if _name_label == null:
		return
	var jdata: Dictionary = GameData.JOBS.get(current_job, GameData.JOBS["warrior"])
	var short_job: String = str(jdata["name"]).split(" ")[0]
	var stealth_tag: String = " 🥷隠密" if is_crouching else ""
	_name_label.text = "[Lv.%d %s] %s%s" % [level, short_job, player_name, stealth_tag]
	_name_label.modulate = Color(1.0, 0.95, 0.55) if is_local else Color(0.88, 0.96, 1.0)
	_hp_label.text = "HP %d / %d" % [hp, max_hp]

func apply_state(p_pos: Vector3, p_yaw: float, p_hp: int, p_max_hp: int, p_level: int, p_job: String, p_weapon: String, p_crouching: bool = false) -> void:
	target_pos = p_pos
	target_yaw = p_yaw
	hp = p_hp
	max_hp = p_max_hp
	is_crouching = p_crouching
	var appearance_changed: bool = (p_job != current_job or p_weapon != equipped_weapon or p_level != level)
	level = p_level
	current_job = p_job
	equipped_weapon = p_weapon
	if appearance_changed:
		_refresh_appearance()
	else:
		_update_overhead_labels()

## アクションシート 4 & 5 再現：ダイナミックな斬撃スラッシュアーク＆桜花エフェクト！
func play_attack_swing() -> void:
	_swing_timer = 0.30
	_spawn_slash_arc()

func _spawn_slash_arc() -> void:
	if _visual_pivot == null:
		return
	var jdata: Dictionary = GameData.JOBS.get(current_job, GameData.JOBS["warrior"])
	var slash_col: Color = Color(1.0, 0.86, 0.32)
	if current_job == "samurai":
		slash_col = Color(1.0, 0.52, 0.76) # 桜一閃ピンク！
	elif current_job in ["mage", "summoner", "magitech", "priest"]:
		slash_col = Color(0.35, 0.88, 1.0) # クリスタル魔力光波！
	else:
		slash_col = jdata["color"].lightened(0.35)

	var arc := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95
	tm.outer_radius = 1.35
	arc.mesh = tm
	arc.position = Vector3(0.0, 0.78, -0.35)
	arc.rotation_degrees = Vector3(12.0, 0.0, -18.0)
	arc.scale = Vector3(0.85, 0.25, 0.85)
	var mat := WorldBuilder.make_mat(slash_col, 0.15, slash_col * 0.9, 0.78)
	arc.material_override = mat
	_visual_pivot.add_child(arc)

	var tw := create_tween()
	tw.tween_property(arc, "scale", Vector3(1.35, 0.25, 1.35), 0.22)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.tween_callback(arc.queue_free)

func show_chat_bubble(message: String) -> void:
	if _chat_label == null:
		return
	_chat_label.text = "💬 " + message
	_chat_label.visible = true
	_chat_timer = 5.0

func spawn_floating_text(text: String, color: Color) -> void:
	var pop := Label3D.new()
	pop.text = text
	pop.position = Vector3(randf_range(-0.3, 0.3), 2.25, 0.0)
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.font_size = 32
	pop.outline_size = 10
	pop.modulate = color
	add_child(pop)
	var tw := create_tween()
	tw.tween_property(pop, "position:y", 3.3, 0.9)
	tw.parallel().tween_property(pop, "modulate:a", 0.0, 0.9)
	tw.tween_callback(pop.queue_free)

func _process(delta: float) -> void:
	var prev_pos := position
	var lerp_xz: float = 18.0 if is_local else 13.0
	var lerp_y: float = 28.0 if is_local else 18.0
	position.x = lerpf(position.x, target_pos.x, clampf(delta * lerp_xz, 0.0, 1.0))
	position.z = lerpf(position.z, target_pos.z, clampf(delta * lerp_xz, 0.0, 1.0))
	position.y = lerpf(position.y, target_pos.y, clampf(delta * lerp_y, 0.0, 1.0))
	_visual_pivot.rotation.y = lerp_angle(_visual_pivot.rotation.y, target_yaw, clampf(delta * 15.0, 0.0, 1.0))

	var airborne: bool = position.y > 0.08
	if _was_airborne and not airborne:
		_land_squash_timer = 0.14
	_was_airborne = airborne

	# 地面に残る影リング
	if _ground_ring != null:
		_ground_ring.position.y = -position.y + 0.02
		var ring_scale: float = clampf(1.0 - position.y * 0.12, 0.42, 1.0)
		_ground_ring.scale = Vector3(ring_scale, 1.0, ring_scale)

	# ================== 5種アクションポーズ（走る・ジャンプ・忍び歩き・攻撃）関節制御 ==================
	var move_dist: float = Vector2(position.x - prev_pos.x, position.z - prev_pos.z).length()
	var moving: bool = move_dist > 0.004

	# HDモデル（Hunyuan3D / TRELLIS / Mixamo）表示時は AnimationPlayer 自動再生＋簡易バウンス
	if _using_hd_model:
		if _swing_timer > 0.0:
			_swing_timer = maxf(0.0, _swing_timer - delta)
		if _hd_anim_player != null:
			var want_key := "attack" if _swing_timer > 0.0 else ("jump" if airborne else ("run" if moving else "idle"))
			_play_matching_anim(_hd_anim_player, want_key)
		var hd_bob: float = 0.0
		if not airborne and moving:
			_walk_phase += delta * (10.0 if is_crouching else 15.0)
			hd_bob = absf(sin(_walk_phase)) * (0.05 if is_crouching else 0.10)
		var hd_scale := Vector3(1.06, 0.72, 1.06) if (is_crouching and not airborne) else Vector3.ONE
		if _land_squash_timer > 0.0:
			_land_squash_timer = maxf(0.0, _land_squash_timer - delta)
			hd_scale = Vector3(1.10, 0.90, 1.10)
		_visual_pivot.position.y = lerpf(_visual_pivot.position.y, hd_bob, clampf(delta * 16.0, 0.0, 1.0))
		_visual_pivot.scale = _visual_pivot.scale.lerp(hd_scale, clampf(delta * 18.0, 0.0, 1.0))
		var y_off_hd: float = -0.35 if (is_crouching and not airborne) else 0.0
		_name_label.position.y = lerpf(_name_label.position.y, 2.28 + y_off_hd, clampf(delta * 14.0, 0.0, 1.0))
		_hp_label.position.y = lerpf(_hp_label.position.y, 2.00 + y_off_hd, clampf(delta * 14.0, 0.0, 1.0))
		_chat_label.position.y = lerpf(_chat_label.position.y, 2.72 + y_off_hd, clampf(delta * 14.0, 0.0, 1.0))
		if _chat_timer > 0.0:
			_chat_timer -= delta
			if _chat_timer <= 0.0 and _chat_label != null:
				_chat_label.visible = false
		return

	_visual_pivot.position.y = 0.0

	var target_torso_y: float = 0.40
	var target_torso_lean: float = 0.0
	var l_leg_x: float = 0.0
	var r_leg_x: float = 0.0
	var l_arm_x: float = 0.0
	var r_arm_x: float = 0.0
	var cape_flap: float = 14.0

	if airborne:
		# 2. JUMP ポーズ：右腕を元気に高く掲げ、脚を躍動的に曲げる！
		r_arm_x = -135.0
		l_arm_x = -35.0
		l_leg_x = 28.0
		r_leg_x = -22.0
		cape_flap = 38.0
	elif is_crouching:
		# 3. CROUCH / STEALTH（忍び歩き）ポーズ：腰を低く落とし、前傾姿勢で警戒！
		target_torso_y = 0.25
		target_torso_lean = -18.0
		if moving:
			_walk_phase += delta * 11.0
			var s: float = sin(_walk_phase)
			l_leg_x = 25.0 + s * 24.0
			r_leg_x = 25.0 - s * 24.0
			l_arm_x = -15.0 - s * 18.0
			r_arm_x = -15.0 + s * 18.0
			target_torso_y += absf(s) * 0.04
		else:
			l_leg_x = 32.0
			r_leg_x = 24.0
			l_arm_x = -20.0
			r_arm_x = -20.0
	elif moving:
		# 1. RUN（元気に走る）ポーズ：手足を大きく前後に振り、マントが後ろへなびく！
		_walk_phase += delta * 16.0
		var s: float = sin(_walk_phase)
		l_leg_x = s * 46.0
		r_leg_x = -s * 46.0
		l_arm_x = -s * 38.0
		r_arm_x = s * 38.0
		target_torso_y = 0.40 + absf(s) * 0.09
		target_torso_lean = -8.0
		cape_flap = 36.0 + absf(s) * 12.0

	# 4 & 5. ATTACK / ULTIMATE スイングモーション（上体ツイスト＋ダイナミックな横薙ぎ）
	var torso_twist_y: float = 0.0
	var r_arm_z: float = -12.0
	if _swing_timer > 0.0:
		_swing_timer = maxf(0.0, _swing_timer - delta)
		var prog: float = 1.0 - (_swing_timer / 0.30)
		var swing_arc: float = sin(prog * PI)
		r_arm_x = -85.0 + prog * 110.0
		r_arm_z = -55.0 * swing_arc
		torso_twist_y = lerpf(-28.0, 32.0, prog)

	_torso_pivot.position.y = lerpf(_torso_pivot.position.y, target_torso_y, clampf(delta * 16.0, 0.0, 1.0))
	_torso_pivot.rotation_degrees.x = lerpf(_torso_pivot.rotation_degrees.x, target_torso_lean, clampf(delta * 14.0, 0.0, 1.0))
	_torso_pivot.rotation_degrees.y = lerpf(_torso_pivot.rotation_degrees.y, torso_twist_y, clampf(delta * 22.0, 0.0, 1.0))

	_left_leg_pivot.rotation_degrees.x = lerpf(_left_leg_pivot.rotation_degrees.x, l_leg_x, clampf(delta * 18.0, 0.0, 1.0))
	_right_leg_pivot.rotation_degrees.x = lerpf(_right_leg_pivot.rotation_degrees.x, r_leg_x, clampf(delta * 18.0, 0.0, 1.0))
	_left_arm_pivot.rotation_degrees.x = lerpf(_left_arm_pivot.rotation_degrees.x, l_arm_x, clampf(delta * 18.0, 0.0, 1.0))
	_left_arm_pivot.rotation_degrees.z = 12.0
	_right_arm_pivot.rotation_degrees.x = lerpf(_right_arm_pivot.rotation_degrees.x, r_arm_x, clampf(delta * 22.0, 0.0, 1.0))
	_right_arm_pivot.rotation_degrees.z = lerpf(_right_arm_pivot.rotation_degrees.z, r_arm_z, clampf(delta * 22.0, 0.0, 1.0))
	_cape_pivot.rotation_degrees.x = lerpf(_cape_pivot.rotation_degrees.x, cape_flap, clampf(delta * 12.0, 0.0, 1.0))

	# 着地時の軽い弾み
	var squash := Vector3.ONE
	if _land_squash_timer > 0.0:
		_land_squash_timer = maxf(0.0, _land_squash_timer - delta)
		squash = Vector3(1.10, 0.90, 1.10)
	_visual_pivot.scale = _visual_pivot.scale.lerp(squash, clampf(delta * 18.0, 0.0, 1.0))

	# 頭上UIの滑らかな高さ追従
	var y_off: float = -0.32 if (is_crouching and not airborne) else 0.0
	_name_label.position.y = lerpf(_name_label.position.y, 2.28 + y_off, clampf(delta * 14.0, 0.0, 1.0))
	_hp_label.position.y = lerpf(_hp_label.position.y, 2.00 + y_off, clampf(delta * 14.0, 0.0, 1.0))
	_chat_label.position.y = lerpf(_chat_label.position.y, 2.72 + y_off, clampf(delta * 14.0, 0.0, 1.0))

	if _chat_timer > 0.0:
		_chat_timer -= delta
		if _chat_timer <= 0.0 and _chat_label != null:
			_chat_label.visible = false

func _play_matching_anim(ap: AnimationPlayer, keyword: String) -> void:
	var list := ap.get_animation_list()
	if list.is_empty():
		return
	var target: String = ""
	for anim_name in list:
		var lower := str(anim_name).to_lower()
		if keyword == "run" and (lower.contains("run") or lower.contains("walk")):
			target = str(anim_name)
			break
		elif keyword == "attack" and (lower.contains("attack") or lower.contains("slash") or lower.contains("swing")):
			target = str(anim_name)
			break
		elif lower.contains(keyword):
			target = str(anim_name)
			break
	if target.is_empty():
		return
	if ap.current_animation != target:
		ap.play(target)
