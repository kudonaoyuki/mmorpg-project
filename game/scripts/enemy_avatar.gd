class_name EnemyAvatar
extends Node3D
## コンセプトアート準拠：Blender製3Dモンスター＆レイドボス表示クラス
## 半透明コア付きスライム・よちよち歩きの森キノコ・2.8m古代守護ゴーレム＋赤い範囲予兆（AoEテレグラフ）対応

var spawn_id: String = ""
var enemy_name: String = "Enemy"
var kind: String = "slime"
var is_boss: bool = false
var hp: int = 100
var max_hp: int = 100
var alive: bool = true

var target_pos: Vector3 = Vector3.ZERO
var _body_pivot: Node3D
var _name_label: Label3D
var _hp_bar: OverheadUi.HpBar
var _telegraph_outer: MeshInstance3D
var _telegraph_inner: MeshInstance3D
var _telegraph_time: float = 0.0
var _telegraph_duration: float = 1.0
var _anim_phase: float = 0.0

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
	if is_inside_tree():
		_build_meshes()

func _ready() -> void:
	if _body_pivot == null and not spawn_id.is_empty():
		_build_meshes()

func _build_meshes() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)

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
		_body_pivot.add_child(model)
	else:
		# フォールバック球体
		var fb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		fb.mesh = sm
		fb.position.y = 0.5
		_body_pivot.add_child(fb)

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

func apply_state(p_pos: Vector3, p_hp: int, p_alive: bool) -> void:
	target_pos = p_pos
	hp = p_hp
	alive = p_alive
	visible = alive
	_refresh_label()

func show_aoe_telegraph(radius: float, duration: float) -> void:
	if _telegraph_outer == null:
		return
	_telegraph_duration = maxf(0.2, duration)
	_telegraph_time = _telegraph_duration
	_telegraph_outer.scale = Vector3(radius, 1.0, radius)
	_telegraph_inner.scale = Vector3(0.1, 1.0, 0.1)
	_telegraph_outer.visible = true
	_telegraph_inner.visible = true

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
	if not alive:
		return
	var diff := Vector2(target_pos.x - position.x, target_pos.z - position.z)
	position = position.lerp(target_pos, clampf(delta * 10.0, 0.0, 1.0))

	if _body_pivot != null:
		if diff.length() > 0.015:
			var desired_yaw := atan2(-diff.x, -diff.y)
			_body_pivot.rotation.y = lerp_angle(_body_pivot.rotation.y, desired_yaw, clampf(delta * 10.0, 0.0, 1.0))

		if is_boss:
			_anim_phase += delta * 3.2
			_body_pivot.position.y = absf(sin(_anim_phase)) * 0.08
			_body_pivot.rotation_degrees.z = sin(_anim_phase) * 2.5
		elif kind == "mushroom":
			# キノコモンスターの可愛いよちよち歩き揺れ！
			_anim_phase += delta * 7.5
			_body_pivot.position.y = absf(sin(_anim_phase)) * 0.07
			_body_pivot.rotation_degrees.z = sin(_anim_phase) * 7.0
		else:
			# スライムのぷるぷる弾성バウンス！
			_anim_phase += delta * 6.2
			var s: float = 1.0 + sin(_anim_phase) * 0.09
			_body_pivot.scale = Vector3(s, 1.0 / s, s)

	if _telegraph_time > 0.0:
		_telegraph_time -= delta
		var progress: float = clampf(1.0 - (_telegraph_time / _telegraph_duration), 0.0, 1.0)
		var max_r: float = _telegraph_outer.scale.x
		var cur_r: float = maxf(0.05, max_r * progress)
		_telegraph_inner.scale = Vector3(cur_r, 1.0, cur_r)
		if _telegraph_time <= 0.0:
			_telegraph_outer.visible = false
			_telegraph_inner.visible = false
