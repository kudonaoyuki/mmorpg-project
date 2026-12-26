class_name EnemyAvatar
extends Node3D
## コンセプトアート準拠：Blender製3Dモンスター＆レイドボス表示クラス
## 半透明コア付きスライム・よちよち歩きの森キノコ・2.8m古代守護ゴーレム＋赤い範囲予兆（AoEテレグラフ）対応
## 骨（Skeleton）を使わず、モデル直下の部品を関節Node3Dで回してモーション再生（HDモデル時は全体モーションに自動切替）

const DEATH_DURATION: float = 0.60
const HIT_FLINCH_DURATION: float = 0.22
const HIT_FLASH_DURATION: float = 0.12
const ATTACK_HIT_PEAK: float = 0.10
const AOE_SLAM_DURATION: float = 0.45

var spawn_id: String = ""
var enemy_name: String = "Enemy"
var kind: String = "slime"
var is_boss: bool = false
var hp: int = 100
var max_hp: int = 100
var alive: bool = true

var target_pos: Vector3 = Vector3.ZERO
var _body_pivot: Node3D
var _model_root: Node3D
var _name_label: Label3D
var _hp_bar: OverheadUi.HpBar
var _telegraph_outer: MeshInstance3D
var _telegraph_inner: MeshInstance3D
var _telegraph_time: float = 0.0
var _telegraph_duration: float = 1.0

# 関節ピボットと初期姿勢
var _rig_ready: bool = false
var _p_torso: Node3D
var _p_head: Node3D
var _p_cap: Node3D
var _p_eyes: Node3D
var _p_arm_l: Node3D
var _p_arm_r: Node3D
var _p_leg_l: Node3D
var _p_leg_r: Node3D
var _managed_pivots: Array[Node3D] = []
var _initial_transforms: Dictionary = {}
var _mesh_nodes: Array[MeshInstance3D] = []
var _golem_pieces: Array[Dictionary] = []

# 状態フラグ・タイマー
var _has_received_state: bool = false
var _dying: bool = false
var _death_timer: float = 0.0
var _hit_timer: float = 0.0
var _flash_timer: float = 0.0
var _flash_active: bool = false
var _attack_timer: float = 0.0
var _attack_duration: float = 0.40
var _attack_yaw: float = 0.0
var _golem_attack_arm_right: bool = true
var _aoe_charging: bool = false
var _aoe_slam_timer: float = 0.0

var _anim_phase: float = 0.0
var _move_cycle: float = 0.0
var _move_blend: float = 0.0
var _model_base_scale: Vector3 = Vector3.ONE

static var _shared_hit_flash_mat: StandardMaterial3D = null

func _get_hit_flash_mat() -> StandardMaterial3D:
	if _shared_hit_flash_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.98, 0.94, 0.80)
		m.no_depth_test = false
		_shared_hit_flash_mat = m
	return _shared_hit_flash_mat

func setup(data: Dictionary) -> void:
	spawn_id = str(data["spawn_id"])
	enemy_name = str(data["name"])
	kind = str(data["kind"])
	is_boss = bool(data.get("is_boss", false))
	max_hp = int(data["max_hp"])
	hp = max_hp
	position = data["pos"]
	target_pos = position
	_anim_phase = randf() * TAU
	_move_cycle = randf()
	if kind == "golem" or is_boss:
		_attack_duration = 0.48
	elif kind == "mushroom":
		_attack_duration = 0.40
	else:
		_attack_duration = 0.36
	if is_inside_tree():
		_build_meshes()

func _ready() -> void:
	if _body_pivot == null and not spawn_id.is_empty():
		_build_meshes()

func _build_meshes() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)
	_rig_ready = false
	_managed_pivots.clear()
	_initial_transforms.clear()
	_mesh_nodes.clear()
	_golem_pieces.clear()

	var base_name: String = "enemy_slime_green.glb"
	var target_h: float = 0.62
	if kind == "golem":
		base_name = "boss_golem.glb"
		target_h = 2.85
	elif kind == "mushroom":
		base_name = "enemy_mushroom.glb"
		target_h = 1.15
	elif enemy_name.find("ブルー") != -1:
		base_name = "enemy_slime_blue.glb"
		target_h = 0.62

	# game/assets/models/hd/ に同名モデルがあれば自動で最優先ロード＆身長・足元位置を正規化！
	var hd_path: String = "res://assets/models/hd/" + base_name
	var glb_path: String = "res://assets/models/" + base_name
	var use_hd: bool = ResourceLoader.exists(hd_path)
	var model := PlayerAvatar.instantiate_glb(hd_path if use_hd else glb_path)
	if model != null:
		if use_hd:
			PlayerAvatar.normalize_glb_to_height(model, target_h)
		elif kind == "slime":
			model.scale = Vector3.ONE * 0.92
		elif kind == "mushroom":
			model.scale = Vector3.ONE * 1.05
		elif kind == "golem":
			model.scale = Vector3.ONE * 1.08
		_model_root = model
		_model_base_scale = model.scale
		_body_pivot.add_child(model)
		_collect_mesh_instances(model)
		if not use_hd:
			if kind == "mushroom":
				_rig_ready = _setup_mushroom_rig(model)
			elif kind == "golem":
				_rig_ready = _setup_golem_rig(model)
	else:
		# フォールバック球体
		var fb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		fb.mesh = sm
		fb.position.y = 0.5
		_body_pivot.add_child(fb)
		_mesh_nodes.append(fb)

	var label_y: float = 3.25 if is_boss else (1.75 if kind == "mushroom" else 1.45)
	_name_label = OverheadUi.make_label(0.36 if is_boss else 0.26, Color(1.0, 0.62, 0.50) if is_boss else Color(1.0, 0.94, 0.80), true)
	_name_label.position = Vector3(0.0, label_y, 0.0)
	_name_label.offset = Vector2(0.0, 22.0)
	add_child(_name_label)

	_hp_bar = OverheadUi.HpBar.new(Color(0.95, 0.52, 0.18) if is_boss else Color(0.90, 0.28, 0.24), 2.6 if is_boss else 1.0)
	_hp_bar.position = Vector3(0.0, label_y, 0.0)
	add_child(_hp_bar)

	# 範囲攻撃予兆（AoEテレグラフ）用リング
	_telegraph_outer = MeshInstance3D.new()
	var out_m := CylinderMesh.new()
	out_m.top_radius = 1.0
	out_m.bottom_radius = 1.0
	out_m.height = 0.04
	_telegraph_outer.mesh = out_m
	_telegraph_outer.position = Vector3(0.0, 0.14, 0.0)
	_telegraph_outer.material_override = WorldBuilder.make_mat(Color(1.0, 0.15, 0.15), 0.5, Color(0.5, 0.05, 0.05), 0.32)
	_telegraph_outer.visible = false
	add_child(_telegraph_outer)

	_telegraph_inner = MeshInstance3D.new()
	var in_m := CylinderMesh.new()
	in_m.top_radius = 1.0
	in_m.bottom_radius = 1.0
	in_m.height = 0.05
	_telegraph_inner.mesh = in_m
	_telegraph_inner.position = Vector3(0.0, 0.16, 0.0)
	_telegraph_inner.material_override = WorldBuilder.make_mat(Color(1.0, 0.25, 0.10), 0.4, Color(0.8, 0.1, 0.05), 0.55)
	_telegraph_inner.visible = false
	add_child(_telegraph_inner)

	_refresh_label()

func _collect_mesh_instances(node: Node) -> void:
	if node is MeshInstance3D:
		_mesh_nodes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child)

func _find_part(model: Node3D, node_name: String) -> Node3D:
	var n := model.get_node_or_null(node_name)
	if n == null and node_name.find("_") != -1:
		n = model.get_node_or_null(node_name.replace("_", "."))
	if n is Node3D:
		return n as Node3D
	return null

func _create_pivot(parent: Node3D, pivot_name: String, model_pos: Vector3, parent_model_pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = pivot_name
	p.position = model_pos - parent_model_pos
	parent.add_child(p)
	_managed_pivots.append(p)
	_initial_transforms[p] = p.transform
	return p

func _reparent_keep_visual(part: Node3D, pivot: Node3D, pivot_model_pos: Vector3, orig_model_xform: Transform3D) -> void:
	var parent := part.get_parent()
	if parent != null:
		parent.remove_child(part)
	pivot.add_child(part)
	var pivot_inv := Transform3D(Basis.IDENTITY, -pivot_model_pos)
	var local_xform := pivot_inv * orig_model_xform
	part.transform = local_xform
	_initial_transforms[part] = local_xform

func _setup_mushroom_rig(model: Node3D) -> bool:
	var leg_l_parts: Array[String] = ["Cylinder"]
	var leg_r_parts: Array[String] = ["Cylinder_001"]
	var arm_l_parts: Array[String] = ["Sphere_001"]
	var arm_r_parts: Array[String] = ["Sphere_002", "Cylinder_002"]
	var cap_parts: Array[String] = [
		"Sphere_003", "Sphere_004", "Sphere_005", "Sphere_006",
		"Sphere_007", "Sphere_008", "Sphere_009"
	]
	var eye_parts: Array[String] = ["Sphere_010", "Sphere_011"]
	var required: Array[String] = []
	required.append_array(leg_l_parts)
	required.append_array(leg_r_parts)
	required.append_array(arm_l_parts)
	required.append_array(arm_r_parts)
	required.append_array(cap_parts)
	required.append_array(eye_parts)

	var found: Dictionary = {}
	for part_name in required:
		var node := _find_part(model, part_name)
		if node == null:
			return false
		found[part_name] = node

	# 残りの胴体部品も収集（Sphere, Cube, Cone〜Cone_007 など）
	var claimed_nodes: Array[Node] = []
	for k in found.keys():
		claimed_nodes.append(found[k])
	var torso_nodes: Array[Node3D] = []
	for child in model.get_children():
		if child is Node3D and not claimed_nodes.has(child):
			torso_nodes.append(child as Node3D)

	var orig_xforms: Dictionary = {}
	for k in found.keys():
		var nd: Node3D = found[k]
		orig_xforms[nd] = nd.transform
	for nd in torso_nodes:
		orig_xforms[nd] = nd.transform

	var torso_pos := Vector3(0.0, 0.24, 0.0)
	var leg_l_pos := Vector3(-0.15, 0.24, 0.0)
	var leg_r_pos := Vector3(0.15, 0.24, 0.0)
	var arm_l_pos := Vector3(-0.28, 0.48, -0.04)
	var arm_r_pos := Vector3(0.28, 0.48, -0.04)
	var cap_pos := Vector3(0.0, 0.74, 0.0)
	var eyes_pos := Vector3(0.0, 0.68, -0.31)

	_p_torso = _create_pivot(model, "PivotTorso", torso_pos, Vector3.ZERO)
	_p_leg_l = _create_pivot(model, "PivotLegL", leg_l_pos, Vector3.ZERO)
	_p_leg_r = _create_pivot(model, "PivotLegR", leg_r_pos, Vector3.ZERO)
	_p_arm_l = _create_pivot(_p_torso, "PivotArmL", arm_l_pos, torso_pos)
	_p_arm_r = _create_pivot(_p_torso, "PivotArmR", arm_r_pos, torso_pos)
	_p_cap = _create_pivot(_p_torso, "PivotCap", cap_pos, torso_pos)
	_p_eyes = _create_pivot(_p_torso, "PivotEyes", eyes_pos, torso_pos)

	for nd in torso_nodes:
		_reparent_keep_visual(nd, _p_torso, torso_pos, orig_xforms[nd])
	for pname in leg_l_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_leg_l, leg_l_pos, orig_xforms[nd])
	for pname in leg_r_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_leg_r, leg_r_pos, orig_xforms[nd])
	for pname in arm_l_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_arm_l, arm_l_pos, orig_xforms[nd])
	for pname in arm_r_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_arm_r, arm_r_pos, orig_xforms[nd])
	for pname in cap_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_cap, cap_pos, orig_xforms[nd])
	for pname in eye_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_eyes, eyes_pos, orig_xforms[nd])
	return true

func _setup_golem_rig(model: Node3D) -> bool:
	var head_parts: Array[String] = ["Icosphere_003", "Cube", "Cube_001"]
	var arm_l_parts: Array[String] = ["Icosphere_004", "Icosphere_005", "Icosphere_006", "Cube_002"]
	var arm_r_parts: Array[String] = ["Icosphere_008", "Icosphere_009", "Icosphere_010", "Cube_003"]
	var leg_l_parts: Array[String] = ["Icosphere_007"]
	var leg_r_parts: Array[String] = ["Icosphere_011"]
	var required: Array[String] = []
	required.append_array(head_parts)
	required.append_array(arm_l_parts)
	required.append_array(arm_r_parts)
	required.append_array(leg_l_parts)
	required.append_array(leg_r_parts)

	var found: Dictionary = {}
	for part_name in required:
		var node := _find_part(model, part_name)
		if node == null:
			return false
		found[part_name] = node

	# 残りの胴体部品（Icosphere, Icosphere_001, Icosphere_002, Cone〜Cone_002 など）
	var claimed_nodes: Array[Node] = []
	for k in found.keys():
		claimed_nodes.append(found[k])
	var torso_nodes: Array[Node3D] = []
	for child in model.get_children():
		if child is Node3D and not claimed_nodes.has(child):
			torso_nodes.append(child as Node3D)

	var orig_xforms: Dictionary = {}
	for k in found.keys():
		var nd: Node3D = found[k]
		orig_xforms[nd] = nd.transform
	for nd in torso_nodes:
		orig_xforms[nd] = nd.transform

	var torso_pos := Vector3(0.0, 0.95, 0.0)
	var head_pos := Vector3(0.0, 2.20, -0.10)
	var arm_l_pos := Vector3(-1.18, 2.05, 0.0)
	var arm_r_pos := Vector3(1.18, 2.05, 0.0)
	var leg_l_pos := Vector3(-0.56, 0.85, 0.0)
	var leg_r_pos := Vector3(0.56, 0.85, 0.0)

	_p_torso = _create_pivot(model, "PivotTorso", torso_pos, Vector3.ZERO)
	_p_leg_l = _create_pivot(model, "PivotLegL", leg_l_pos, Vector3.ZERO)
	_p_leg_r = _create_pivot(model, "PivotLegR", leg_r_pos, Vector3.ZERO)
	_p_head = _create_pivot(_p_torso, "PivotHead", head_pos, torso_pos)
	_p_arm_l = _create_pivot(_p_torso, "PivotArmL", arm_l_pos, torso_pos)
	_p_arm_r = _create_pivot(_p_torso, "PivotArmR", arm_r_pos, torso_pos)

	for nd in torso_nodes:
		_reparent_keep_visual(nd, _p_torso, torso_pos, orig_xforms[nd])
		_register_golem_piece(nd, torso_pos, orig_xforms[nd])
	for pname in head_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_head, head_pos, orig_xforms[nd])
		_register_golem_piece(nd, head_pos, orig_xforms[nd])
	for pname in arm_l_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_arm_l, arm_l_pos, orig_xforms[nd])
		_register_golem_piece(nd, arm_l_pos, orig_xforms[nd])
	for pname in arm_r_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_arm_r, arm_r_pos, orig_xforms[nd])
		_register_golem_piece(nd, arm_r_pos, orig_xforms[nd])
	for pname in leg_l_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_leg_l, leg_l_pos, orig_xforms[nd])
		_register_golem_piece(nd, leg_l_pos, orig_xforms[nd])
	for pname in leg_r_parts:
		var nd: Node3D = found[pname]
		_reparent_keep_visual(nd, _p_leg_r, leg_r_pos, orig_xforms[nd])
		_register_golem_piece(nd, leg_r_pos, orig_xforms[nd])
	return true

func _register_golem_piece(node: Node3D, pivot_model_pos: Vector3, orig_model_xform: Transform3D) -> void:
	# 決定的な飛び散り方向・回転を計算（岩が崩れて地面に転がる表現）
	var p := orig_model_xform.origin
	var radial := Vector3(p.x, 0.0, p.z)
	if radial.length() < 0.08:
		radial = Vector3(0.25 if _golem_pieces.size() % 2 == 0 else -0.25, 0.0, -0.35 if p.z <= 0.0 else 0.45)
	var dir := radial.normalized()
	var idx_f: float = float(_golem_pieces.size())
	var speed: float = 1.65 + fmod(idx_f * 0.47, 1.45)
	var lift: float = 1.2 + clampf(p.y * 0.55, 0.0, 1.6)
	var floor_y_local: float = 0.22 - pivot_model_pos.y
	var spin_axis := Vector3(sin(idx_f * 1.7 + 0.3), cos(idx_f * 1.1) * 0.6, cos(idx_f * 2.3 + 0.5)).normalized()
	var spin_speed: float = 4.2 + fmod(idx_f * 1.3, 4.0)
	_golem_pieces.append({
		"node": node,
		"base_xform": _initial_transforms[node],
		"vel": Vector3(dir.x * speed, lift, dir.z * speed),
		"floor_y": floor_y_local,
		"spin_axis": spin_axis,
		"spin_speed": spin_speed,
	})

func _set_ui_visible(flag: bool) -> void:
	if _name_label != null:
		_name_label.visible = flag
	if _hp_bar != null:
		_hp_bar.visible = flag

func _clear_telegraph() -> void:
	_telegraph_time = 0.0
	if _telegraph_outer != null:
		_telegraph_outer.visible = false
	if _telegraph_inner != null:
		_telegraph_inner.visible = false

func _set_flash(active: bool) -> void:
	if _flash_active == active:
		return
	_flash_active = active
	var mat: StandardMaterial3D = _get_hit_flash_mat() if active else null
	for m in _mesh_nodes:
		if is_instance_valid(m):
			m.material_overlay = mat

func _reset_all_poses_and_states() -> void:
	_attack_timer = 0.0
	_hit_timer = 0.0
	_flash_timer = 0.0
	_aoe_charging = false
	_aoe_slam_timer = 0.0
	_move_blend = 0.0
	_clear_telegraph()
	_set_flash(false)
	if _body_pivot != null:
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
		_body_pivot.scale = Vector3.ONE
	if _model_root != null:
		_model_root.scale = _model_base_scale
		_model_root.position = Vector3.ZERO
		_model_root.rotation = Vector3.ZERO
	for key in _initial_transforms.keys():
		if is_instance_valid(key):
			(key as Node3D).transform = _initial_transforms[key]

func apply_state(p_pos: Vector3, p_hp: int, p_alive: bool) -> void:
	if not _has_received_state:
		_has_received_state = true
		position = p_pos
		target_pos = p_pos
		hp = p_hp
		alive = p_alive
		_dying = false
		_death_timer = 0.0
		_clear_telegraph()
		_reset_all_poses_and_states()
		visible = alive
		_set_ui_visible(alive)
		_refresh_label()
		return

	var prev_alive: bool = alive
	var prev_hp: int = hp
	target_pos = p_pos
	hp = p_hp

	if prev_alive and not p_alive:
		# 撃破：名前・HPバー・予兆はすぐ消し、約0.6秒の倒れる動きのあとで非表示にする
		alive = false
		_dying = true
		_death_timer = 0.0
		_attack_timer = 0.0
		_aoe_charging = false
		_aoe_slam_timer = 0.0
		_hit_timer = 0.0
		_flash_timer = 0.0
		_clear_telegraph()
		_set_flash(false)
		_set_ui_visible(false)
		visible = true
		_refresh_label()
		return

	if not prev_alive and p_alive:
		# 復活：姿勢・大きさ・位置を元に戻してから表示する（倒れた場所から滑ってこないように即時位置合わせ）
		alive = true
		_dying = false
		_death_timer = 0.0
		position = p_pos
		_reset_all_poses_and_states()
		visible = true
		_set_ui_visible(true)
		_refresh_label()
		return

	alive = p_alive
	if alive and p_hp < prev_hp:
		_hit_timer = HIT_FLINCH_DURATION
		_flash_timer = HIT_FLASH_DURATION
		_set_flash(true)
	_refresh_label()

func play_attack(target_world_pos: Vector3) -> void:
	if not alive or _dying:
		return
	var to_target := Vector2(target_world_pos.x - position.x, target_world_pos.z - position.z)
	if to_target.length() > 0.01:
		_attack_yaw = atan2(-to_target.x, -to_target.y)
	elif _body_pivot != null:
		_attack_yaw = _body_pivot.rotation.y
	_attack_timer = _attack_duration
	if kind == "golem" or is_boss:
		_golem_attack_arm_right = not _golem_attack_arm_right

func show_aoe_telegraph(radius: float, duration: float) -> void:
	if _telegraph_outer == null or not alive or _dying:
		return
	_telegraph_duration = maxf(0.2, duration)
	_telegraph_time = _telegraph_duration
	_telegraph_outer.scale = Vector3(radius, 1.0, radius)
	_telegraph_inner.scale = Vector3(0.1, 1.0, 0.1)
	_telegraph_outer.visible = true
	_telegraph_inner.visible = true
	if kind == "golem" or is_boss:
		_aoe_charging = true
		_aoe_slam_timer = 0.0

func spawn_damage_text(text: String, color: Color) -> void:
	var pop := OverheadUi.make_label(0.42, color, true)
	pop.text = text
	pop.position = Vector3(randf_range(-0.4, 0.4), 2.7 if is_boss else 1.5, 0.0)
	add_child(pop)
	var tw := create_tween()
	tw.tween_property(pop, "position:y", pop.position.y + 1.1, 0.8)
	tw.parallel().tween_property(pop, "modulate:a", 0.0, 0.8)
	tw.parallel().tween_property(pop, "outline_modulate:a", 0.0, 0.8)
	tw.tween_callback(pop.queue_free)

func _refresh_label() -> void:
	if _name_label != null:
		_name_label.text = enemy_name
		_hp_bar.set_values(hp, max_hp)

func _process(delta: float) -> void:
	if not alive and not _dying:
		return

	if _dying:
		_process_death(delta)
		return

	var diff := Vector2(target_pos.x - position.x, target_pos.z - position.z)
	var dist: float = diff.length()
	position = position.lerp(target_pos, clampf(delta * 10.0, 0.0, 1.0))

	# 移動中かどうかのなめらかな判定
	var target_move: float = 1.0 if dist > 0.04 else 0.0
	_move_blend = lerpf(_move_blend, target_move, clampf(delta * 10.0, 0.0, 1.0))

	# フラッシュ更新
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash_timer = 0.0
			_set_flash(false)

	# 範囲予兆更新（終了瞬間にゴーレムが地面へたたきつける）
	if _telegraph_time > 0.0:
		_telegraph_time -= delta
		var progress: float = clampf(1.0 - (_telegraph_time / _telegraph_duration), 0.0, 1.0)
		var max_r: float = _telegraph_outer.scale.x
		var cur_r: float = maxf(0.05, max_r * progress)
		_telegraph_inner.scale = Vector3(cur_r, 1.0, cur_r)
		if _telegraph_time <= 0.0:
			_clear_telegraph()
			if _aoe_charging:
				_aoe_charging = false
				_aoe_slam_timer = AOE_SLAM_DURATION

	if _body_pivot == null:
		return

	# 向き制御（攻撃中は相手方向を素早く向く）
	if _attack_timer > 0.0:
		_body_pivot.rotation.y = lerp_angle(_body_pivot.rotation.y, _attack_yaw, clampf(delta * 26.0, 0.0, 1.0))
	elif dist > 0.02:
		var desired_yaw := atan2(-diff.x, -diff.y)
		_body_pivot.rotation.y = lerp_angle(_body_pivot.rotation.y, desired_yaw, clampf(delta * 10.0, 0.0, 1.0))

	# タイマー進行
	var atk_elapsed: float = -1.0
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
		atk_elapsed = _attack_duration - _attack_timer

	var hit_amt: float = 0.0
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
		var hp_ratio: float = _hit_timer / HIT_FLINCH_DURATION
		hit_amt = sin(hp_ratio * PI * 0.5)

	var aoe_slam_elapsed: float = -1.0
	if _aoe_slam_timer > 0.0:
		_aoe_slam_timer = maxf(0.0, _aoe_slam_timer - delta)
		aoe_slam_elapsed = AOE_SLAM_DURATION - _aoe_slam_timer

	_anim_phase += delta * (2.6 if (kind == "golem" or is_boss) else (3.6 if kind == "mushroom" else 3.2))
	_move_cycle = fmod(_move_cycle + delta * (1.15 if (kind == "golem" or is_boss) else (2.4 if kind == "mushroom" else 2.25)), 1.0)

	# ベース姿勢を初期化してから加算合成
	_body_pivot.position = Vector3.ZERO
	_body_pivot.rotation.x = 0.0
	_body_pivot.rotation.z = 0.0
	_body_pivot.scale = Vector3.ONE
	for pv in _managed_pivots:
		pv.transform = _initial_transforms[pv]

	if kind == "golem" or is_boss:
		_animate_golem(atk_elapsed, hit_amt, aoe_slam_elapsed)
	elif kind == "mushroom":
		_animate_mushroom(atk_elapsed, hit_amt)
	else:
		_animate_slime(atk_elapsed, hit_amt)

func _animate_slime(atk_elapsed: float, hit_amt: float) -> void:
	# 待機中の小さな呼吸
	var breath: float = sin(_anim_phase) * 0.045
	var sy: float = 1.0 + breath
	var sxz: float = 1.0 - breath * 0.5
	var pos_y: float = 0.0
	var pos_z: float = 0.0
	var rot_x: float = 0.0

	# 移動：縮む → 跳ねる → 着地でつぶれる
	if _move_blend > 0.02:
		var hop_y: float = 0.0
		var hop_sy: float = 1.0
		if _move_cycle < 0.22:
			var t: float = _move_cycle / 0.22
			hop_sy = 1.0 - sin(t * PI) * 0.30
		elif _move_cycle < 0.78:
			var t: float = (_move_cycle - 0.22) / 0.56
			hop_y = sin(t * PI) * 0.36
			var airborne_stretch: float = absf(cos(t * PI)) * 0.20
			hop_sy = 1.0 + airborne_stretch
			rot_x += (0.5 - t) * -0.22
		else:
			var t: float = (_move_cycle - 0.78) / 0.22
			hop_sy = 1.0 - sin(t * PI) * 0.32
		pos_y += hop_y * _move_blend
		sy = lerpf(sy, hop_sy, _move_blend)
		sxz = lerpf(sxz, 1.0 / maxf(0.60, sqrt(hop_sy)), _move_blend)

	# 攻撃：約0.1秒で相手へ素早く体当たりし、弾んで戻る
	if atk_elapsed >= 0.0:
		var lunge: float = 0.0
		if atk_elapsed <= ATTACK_HIT_PEAK:
			var t: float = atk_elapsed / ATTACK_HIT_PEAK
			lunge = sin(t * PI * 0.5)
			sy = lerpf(sy, 0.78, lunge)
			sxz = lerpf(sxz, 1.22, lunge)
			pos_y += lunge * 0.14
			rot_x -= lunge * 0.32
		else:
			var t: float = clampf((atk_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, _attack_duration - ATTACK_HIT_PEAK), 0.0, 1.0)
			lunge = (1.0 - t) * (1.0 - t)
			var rebound_squash: float = sin(t * PI) * 0.16
			sy -= rebound_squash
			sxz += rebound_squash * 0.65
			rot_x -= lunge * 0.18
		pos_z -= lunge * 0.85

	# 被弾：のけぞり＋軽くつぶれる
	if hit_amt > 0.0:
		rot_x += hit_amt * 0.42
		pos_z += hit_amt * 0.26
		sy -= hit_amt * 0.20
		sxz += hit_amt * 0.16

	sy = maxf(0.45, sy)
	sxz = maxf(0.65, sxz)
	_body_pivot.position = Vector3(0.0, pos_y, pos_z)
	_body_pivot.rotation.x = rot_x
	_body_pivot.scale = Vector3(sxz, sy, sxz)

func _animate_mushroom(atk_elapsed: float, hit_amt: float) -> void:
	var breath: float = sin(_anim_phase)
	if not _rig_ready:
		# HDモデル／部品欠損時は体全体の動きだけにする
		var hop: float = absf(sin(_move_cycle * TAU)) * 0.08 * _move_blend
		var sway: float = sin(_move_cycle * TAU) * 0.12 * _move_blend
		var pitch: float = -0.02 * breath
		var pz: float = 0.0
		if atk_elapsed >= 0.0:
			var lunge: float = (atk_elapsed / ATTACK_HIT_PEAK) if atk_elapsed <= ATTACK_HIT_PEAK else pow(1.0 - clampf((atk_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, _attack_duration - ATTACK_HIT_PEAK), 0.0, 1.0), 2.0)
			pitch -= lunge * 0.60
			pz -= lunge * 0.55
		if hit_amt > 0.0:
			pitch += hit_amt * 0.48
			pz += hit_amt * 0.22
		_body_pivot.position = Vector3(0.0, hop, pz)
		_body_pivot.rotation = Vector3(pitch, _body_pivot.rotation.y, sway)
		_body_pivot.scale = Vector3(1.0 - breath * 0.02, 1.0 + breath * 0.03, 1.0 - breath * 0.02)
		return

	# 待機中の呼吸
	_p_torso.position.y += breath * 0.022
	_p_cap.position.y += breath * 0.014
	_p_cap.scale = Vector3(1.0 - breath * 0.025, 1.0 + breath * 0.03, 1.0 - breath * 0.025)
	_p_arm_l.rotation.z = -0.06 - breath * 0.05
	_p_arm_r.rotation.z = 0.06 + breath * 0.05

	# 移動：足を交互に動かす＋よちよち揺れ
	if _move_blend > 0.02:
		var walk_s: float = sin(_move_cycle * TAU)
		var walk_c: float = absf(walk_s)
		_p_leg_l.rotation.x += walk_s * 0.72 * _move_blend
		_p_leg_r.rotation.x -= walk_s * 0.72 * _move_blend
		_p_arm_l.rotation.x -= walk_s * 0.58 * _move_blend
		_p_arm_r.rotation.x += walk_s * 0.58 * _move_blend
		_body_pivot.position.y += walk_c * 0.065 * _move_blend
		_p_torso.rotation.z += walk_s * 0.14 * _move_blend
		_p_cap.rotation.z += walk_s * 0.10 * _move_blend
		_p_torso.rotation.x -= 0.08 * _move_blend

	# 攻撃：頭突き（約0.1秒でかさを前へ突き出す）
	if atk_elapsed >= 0.0:
		var f: float = 0.0
		if atk_elapsed <= ATTACK_HIT_PEAK:
			f = sin((atk_elapsed / ATTACK_HIT_PEAK) * PI * 0.5)
		else:
			var t: float = clampf((atk_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, _attack_duration - ATTACK_HIT_PEAK), 0.0, 1.0)
			f = pow(1.0 - t, 1.8)
		_body_pivot.position.z -= f * 0.52
		_body_pivot.position.y += sin(clampf(atk_elapsed / _attack_duration, 0.0, 1.0) * PI) * 0.08
		_p_torso.rotation.x -= f * 0.62
		_p_cap.rotation.x -= f * 0.34
		_p_eyes.rotation.x -= f * 0.12
		_p_arm_l.rotation.x -= f * 0.85
		_p_arm_r.rotation.x -= f * 0.85

	# 被弾：のけぞり
	if hit_amt > 0.0:
		_body_pivot.position.z += hit_amt * 0.24
		_p_torso.rotation.x += hit_amt * 0.48
		_p_cap.rotation.x += hit_amt * 0.24
		_p_arm_l.rotation.z -= hit_amt * 0.35
		_p_arm_r.rotation.z += hit_amt * 0.35

func _animate_golem(atk_elapsed: float, hit_amt: float, aoe_slam_elapsed: float) -> void:
	var breath: float = sin(_anim_phase)
	if not _rig_ready:
		# HDモデル／部品欠損時は体全体の動きだけにする
		var stomp: float = absf(sin(_move_cycle * TAU)) * 0.09 * _move_blend
		var sway: float = sin(_move_cycle * TAU) * 0.05 * _move_blend
		var pitch: float = 0.0
		var pz: float = 0.0
		if _aoe_charging:
			var p: float = clampf(1.0 - (_telegraph_time / maxf(0.1, _telegraph_duration)), 0.0, 1.0)
			pitch = 0.20 * p
			stomp += 0.12 * p
		elif aoe_slam_elapsed >= 0.0:
			var sf: float = (aoe_slam_elapsed / ATTACK_HIT_PEAK) if aoe_slam_elapsed <= ATTACK_HIT_PEAK else pow(1.0 - clampf((aoe_slam_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, AOE_SLAM_DURATION - ATTACK_HIT_PEAK), 0.0, 1.0), 1.6)
			pitch = -0.35 * sf
			pz -= 0.35 * sf
		elif atk_elapsed >= 0.0:
			var f: float = (atk_elapsed / ATTACK_HIT_PEAK) if atk_elapsed <= ATTACK_HIT_PEAK else pow(1.0 - clampf((atk_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, _attack_duration - ATTACK_HIT_PEAK), 0.0, 1.0), 1.8)
			pitch = -0.28 * f
			pz -= 0.45 * f
		if hit_amt > 0.0:
			pitch += hit_amt * 0.22
			pz += hit_amt * 0.18
		_body_pivot.position = Vector3(0.0, breath * 0.03 + stomp, pz)
		_body_pivot.rotation = Vector3(pitch, _body_pivot.rotation.y, sway)
		return

	# 待機中の重い呼吸
	_p_torso.position.y += breath * 0.035
	_p_head.position.y += breath * 0.018
	_p_arm_l.rotation.z = -0.05 - breath * 0.035
	_p_arm_r.rotation.z = 0.05 + breath * 0.035

	# 移動：重い足取り
	if _move_blend > 0.02:
		var stride: float = sin(_move_cycle * TAU)
		var stomp: float = absf(stride)
		_p_leg_l.rotation.x += stride * 0.46 * _move_blend
		_p_leg_r.rotation.x -= stride * 0.46 * _move_blend
		_p_arm_l.rotation.x -= stride * 0.36 * _move_blend
		_p_arm_r.rotation.x += stride * 0.36 * _move_blend
		_body_pivot.position.y += (1.0 - stomp) * 0.06 * _move_blend - 0.02 * _move_blend
		_p_torso.rotation.y += stride * 0.11 * _move_blend
		_p_torso.rotation.z += stride * 0.065 * _move_blend
		_p_head.rotation.y -= stride * 0.06 * _move_blend

	# 範囲攻撃：予兆中に両腕を上げ、終わる瞬間に地面へたたきつける
	if _aoe_charging and _telegraph_duration > 0.0:
		var progress: float = clampf(1.0 - (_telegraph_time / _telegraph_duration), 0.0, 1.0)
		var raise: float = clampf(progress / 0.70, 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - raise, 2.0)
		var tremor: float = sin(_anim_phase * 22.0) * 0.045 * clampf((progress - 0.55) / 0.45, 0.0, 1.0)
		_p_arm_l.rotation.x = deg_to_rad(145.0) * eased + tremor
		_p_arm_r.rotation.x = deg_to_rad(145.0) * eased - tremor
		_p_arm_l.rotation.z = deg_to_rad(-18.0) * eased
		_p_arm_r.rotation.z = deg_to_rad(18.0) * eased
		_p_torso.rotation.x = deg_to_rad(14.0) * eased
		_p_head.rotation.x = deg_to_rad(12.0) * eased
		_body_pivot.position.y += 0.08 * eased
	elif aoe_slam_elapsed >= 0.0:
		var slam_f: float = 0.0
		if aoe_slam_elapsed <= ATTACK_HIT_PEAK:
			var t: float = aoe_slam_elapsed / ATTACK_HIT_PEAK
			slam_f = sin(t * PI * 0.5)
			# 上げきった位置（+145°）から地面方向（+25°）へ叩き下ろす
			var arm_x: float = lerpf(deg_to_rad(145.0), deg_to_rad(25.0), slam_f)
			_p_arm_l.rotation.x = arm_x
			_p_arm_r.rotation.x = arm_x
			_p_arm_l.rotation.z = deg_to_rad(-12.0) * (1.0 - slam_f * 0.5)
			_p_arm_r.rotation.z = deg_to_rad(12.0) * (1.0 - slam_f * 0.5)
			_p_torso.rotation.x = lerpf(deg_to_rad(14.0), deg_to_rad(-34.0), slam_f)
			_p_head.rotation.x = lerpf(deg_to_rad(12.0), deg_to_rad(-18.0), slam_f)
			_body_pivot.position.y -= 0.24 * slam_f
		else:
			var t: float = clampf((aoe_slam_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, AOE_SLAM_DURATION - ATTACK_HIT_PEAK), 0.0, 1.0)
			var hold: float = pow(1.0 - t, 1.8)
			var quake: float = sin(t * 28.0) * 0.04 * (1.0 - t)
			_p_arm_l.rotation.x = deg_to_rad(25.0) * hold
			_p_arm_r.rotation.x = deg_to_rad(25.0) * hold
			_p_torso.rotation.x = deg_to_rad(-34.0) * hold
			_p_head.rotation.x = deg_to_rad(-18.0) * hold
			_body_pivot.position.y += quake - 0.22 * hold
	elif atk_elapsed >= 0.0:
		# 通常攻撃：片腕を素早く振り下ろす（約0.1秒でヒット位置）
		var arm_active: Node3D = _p_arm_r if _golem_attack_arm_right else _p_arm_l
		var arm_other: Node3D = _p_arm_l if _golem_attack_arm_right else _p_arm_r
		var twist_sign: float = -1.0 if _golem_attack_arm_right else 1.0
		if atk_elapsed <= ATTACK_HIT_PEAK:
			var t: float = atk_elapsed / ATTACK_HIT_PEAK
			var slam: float = sin(t * PI * 0.5)
			arm_active.rotation.x = lerpf(deg_to_rad(125.0), deg_to_rad(18.0), slam)
			arm_other.rotation.x = deg_to_rad(-28.0) * slam
			_p_torso.rotation.x = deg_to_rad(-26.0) * slam
			_p_torso.rotation.y = deg_to_rad(22.0) * twist_sign * slam
			_body_pivot.position.z -= 0.42 * slam
		else:
			var t: float = clampf((atk_elapsed - ATTACK_HIT_PEAK) / maxf(0.05, _attack_duration - ATTACK_HIT_PEAK), 0.0, 1.0)
			var rec: float = pow(1.0 - t, 1.6)
			arm_active.rotation.x = deg_to_rad(18.0) * rec
			arm_other.rotation.x = deg_to_rad(-28.0) * rec
			_p_torso.rotation.x = deg_to_rad(-26.0) * rec
			_p_torso.rotation.y = deg_to_rad(22.0) * twist_sign * rec
			_body_pivot.position.z -= 0.42 * rec

	# 被弾：重い体でのけぞり
	if hit_amt > 0.0:
		_body_pivot.position.z += hit_amt * 0.22
		_p_torso.rotation.x += hit_amt * 0.24
		_p_head.rotation.x += hit_amt * 0.20

func _process_death(delta: float) -> void:
	_death_timer += delta
	var t: float = clampf(_death_timer / DEATH_DURATION, 0.0, 1.0)
	if _body_pivot == null:
		if _death_timer >= DEATH_DURATION:
			_dying = false
			visible = false
		return

	var vanish: float = 1.0
	if t > 0.72:
		vanish = clampf(1.0 - ((t - 0.72) / 0.28), 0.0, 1.0)

	if kind == "golem" or is_boss:
		if _rig_ready and _golem_pieces.size() > 0:
			# 岩が崩れて飛び散り、最後に小さく消える
			for pv in _managed_pivots:
				pv.transform = _initial_transforms[pv]
			_body_pivot.position = Vector3(0.0, -0.15 * t, 0.0)
			_body_pivot.rotation.x = 0.0
			_body_pivot.rotation.z = 0.0
			_body_pivot.scale = Vector3.ONE
			var sec: float = _death_timer
			for piece in _golem_pieces:
				var nd: Node3D = piece["node"]
				var base_xform: Transform3D = piece["base_xform"]
				var vel: Vector3 = piece["vel"]
				var floor_y: float = float(piece["floor_y"])
				var spin_axis: Vector3 = piece["spin_axis"]
				var spin_speed: float = float(piece["spin_speed"])
				var offset := Vector3(vel.x * sec, vel.y * sec - 6.8 * sec * sec, vel.z * sec)
				var new_origin := base_xform.origin + offset
				if new_origin.y < floor_y:
					new_origin.y = floor_y
				var rot_basis := Basis(spin_axis, spin_speed * sec) * base_xform.basis
				nd.transform = Transform3D(rot_basis.scaled(Vector3.ONE * maxf(0.001, vanish)), new_origin)
		else:
			_body_pivot.rotation.x = t * deg_to_rad(85.0)
			_body_pivot.position.y = -t * 0.65
			_body_pivot.scale = Vector3.ONE * maxf(0.001, vanish)
	elif kind == "mushroom":
		# ひっくり返って消える（地面に埋まらないよう回転角に合わせて持ち上げる）
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		var flip_rad: float = ease_t * deg_to_rad(158.0)
		var hop: float = sin(minf(1.0, t * 1.4) * PI) * 0.28
		var flip_lift: float = (1.0 - cos(flip_rad)) * 0.62
		_body_pivot.position = Vector3(0.0, (flip_lift + hop) * maxf(0.001, vanish), t * 0.32)
		_body_pivot.rotation.x = flip_rad
		_body_pivot.rotation.z = ease_t * deg_to_rad(18.0)
		_body_pivot.scale = Vector3.ONE * maxf(0.001, vanish)
	else:
		# スライム：平たくつぶれて消える
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		var flat_y: float = maxf(0.05, 1.0 - ease_t * 0.92) * maxf(0.001, vanish)
		var spread_xz: float = (1.0 + ease_t * 0.90) * maxf(0.001, vanish)
		_body_pivot.position = Vector3(0.0, 0.0, 0.0)
		_body_pivot.rotation.x = 0.0
		_body_pivot.rotation.z = 0.0
		_body_pivot.scale = Vector3(spread_xz, flat_y, spread_xz)

	if _death_timer >= DEATH_DURATION:
		_dying = false
		visible = false
		_reset_all_poses_and_states()
