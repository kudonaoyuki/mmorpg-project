class_name ZoneWorld
extends Node3D
## サーバー権威型（Server Authoritative）のリアルタイム・ゾーンワールド管理
## 全16職業・SPスキルツリー補正・職業固有奥義[3]・5大生活熟練度ボーナスをサーバー権威で統合処理します

signal local_stats_updated(stats: Dictionary)
signal chat_received(sender_name: String, message: String, is_system: bool)
signal inventory_refresh_requested()
signal connection_established()
signal connection_failed_msg(reason: String)

var backend_url: String = GameData.DEFAULT_BACKEND_URL
var is_dedicated_server: bool = false
var is_active: bool = false

var _local_profile: Dictionary = {}
var _players_root: Node3D
var _enemies_root: Node3D
var _effects_root: Node3D

var _player_avatars: Dictionary = {}
var _server_players: Dictionary = {}
var _enemy_avatars: Dictionary = {}
var _server_enemies: Dictionary = {}

var _sync_accum: float = 0.0
var _save_accum: float = 0.0
var _local_move_sent_accum: float = 0.0
var _current_move_vec: Vector2 = Vector2.ZERO
var _local_crouching: bool = false
var _local_vel_y: float = 0.0
var _local_speed_mult: float = 1.0

const JUMP_VELOCITY: float = 9.2
const GRAVITY: float = 25.0

func _ready() -> void:
	WorldBuilder.build_visual_world(self)

	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)

	_enemies_root = Node3D.new()
	_enemies_root.name = "Enemies"
	add_child(_enemies_root)

	_effects_root = Node3D.new()
	_effects_root.name = "Effects"
	add_child(_effects_root)

	_setup_enemy_nodes()

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _setup_enemy_nodes() -> void:
	for edata in GameData.ENEMY_SPAWNS:
		var sid: String = str(edata["spawn_id"])
		var avatar := EnemyAvatar.new()
		avatar.name = sid
		_enemies_root.add_child(avatar)
		avatar.setup(edata)
		_enemy_avatars[sid] = avatar

		_server_enemies[sid] = {
			"data": edata,
			"pos": edata["pos"],
			"home_pos": edata["pos"],
			"hp": int(edata["max_hp"]),
			"max_hp": int(edata["max_hp"]),
			"alive": true,
			"respawn_timer": 0.0,
			"attack_cd": 1.5,
			"aoe_cd": 5.5,
			"aoe_charging": false,
			"aoe_timer": 0.0,
			"aoe_radius": 4.8
		}

func start_dedicated_server(port: int, p_backend_url: String) -> Error:
	backend_url = p_backend_url
	is_dedicated_server = true
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 64)
	if err != OK:
		push_error("[ZoneServer] Failed to start ENet server on port %d (err=%d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	is_active = true
	print("[ZoneServer] Eternia Authoritative 3D Zone Server listening on UDP port %d" % port)
	return OK

func start_listen_host(port: int, p_backend_url: String, profile: Dictionary) -> Error:
	backend_url = p_backend_url
	is_dedicated_server = false
	_local_profile = profile
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 32)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_active = true
	_register_player_on_server(1, profile)
	connection_established.emit()
	return OK

func join_remote_server(host: String, port: int, p_backend_url: String, profile: Dictionary) -> Error:
	backend_url = p_backend_url
	is_dedicated_server = false
	_local_profile = profile
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK

func get_local_avatar() -> PlayerAvatar:
	if not is_active or multiplayer.multiplayer_peer == null:
		return null
	return _player_avatars.get(multiplayer.get_unique_id(), null)

func set_move_input(vec: Vector2) -> void:
	_current_move_vec = vec.limit_length(1.0)

func set_crouch_input(crouching: bool) -> void:
	_local_crouching = crouching

func request_jump() -> void:
	if not is_active:
		return
	# クライアント予測で押した瞬間にレスポンスよく跳ねる！
	var my_av := get_local_avatar()
	if my_av != null and my_av.target_pos.y <= 0.05:
		_local_vel_y = JUMP_VELOCITY
	if multiplayer.is_server():
		_handle_jump_on_server(1)
	else:
		rpc_id(1, "_rpc_request_jump")

func _on_connected_to_server() -> void:
	is_active = true
	connection_established.emit()
	rpc_id(1, "_rpc_register_player", _local_profile)

func _on_connection_failed() -> void:
	is_active = false
	connection_failed_msg.emit("ワールドサーバーに接続できませんでした。サーバーが起動しているか確認してください。")

func _on_server_disconnected() -> void:
	is_active = false
	chat_received.emit("SYSTEM", "サーバーとの接続が切断されました。", true)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[ZoneServer] Peer connected: %d" % id)

func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and _server_players.has(id):
		var pname: String = str(_server_players[id]["name"])
		_save_character_to_backend(_server_players[id])
		_server_players.erase(id)
		rpc("_rpc_despawn_player", id)
		_rpc_despawn_player(id)
		_broadcast_system_chat("%s がログアウトしました。" % pname)

@rpc("any_peer", "reliable")
func _rpc_register_player(profile: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	_register_player_on_server(sender_id, profile)

func _calc_max_hp(job: String, level: int, learned_skills: Dictionary) -> int:
	var jdata: Dictionary = GameData.JOBS.get(job, GameData.JOBS["warrior"])
	var def_rank: int = int(learned_skills.get("def_1", 0))
	return int(jdata["max_hp"]) + (level - 1) * 20 + def_rank * 25

func _calc_speed_mult(learned_skills: Dictionary) -> float:
	var def_rank: int = int(learned_skills.get("def_1", 0))
	return 1.0 + float(def_rank) * 0.08

func _calc_cd_mult(learned_skills: Dictionary) -> float:
	var sup_rank: int = int(learned_skills.get("master_sup", 0))
	return maxf(0.55, 1.0 - float(sup_rank) * 0.20)

func _register_player_on_server(peer_id: int, profile: Dictionary) -> void:
	var job: String = str(profile.get("current_job", "warrior"))
	if not GameData.JOBS.has(job):
		job = "warrior"
	var level: int = maxi(1, int(profile.get("level", 1)))
	var learned: Dictionary = profile.get("learned_skills", {}) if profile.get("learned_skills", {}) is Dictionary else {}
	var life_skills: Dictionary = profile.get("life_skills", {}) if profile.get("life_skills", {}) is Dictionary else {}
	var sp: int = int(profile.get("skill_points", 2))
	var jdata: Dictionary = GameData.JOBS[job]
	var max_hp: int = _calc_max_hp(job, level, learned)
	var weapon: String = str(profile.get("equipped_weapon", jdata["default_weapon"]))
	var spawn_x: float = clampf(float(profile.get("pos_x", randf_range(-2.5, 2.5))), -20.0, 20.0)
	var spawn_z: float = clampf(float(profile.get("pos_z", randf_range(2.8, 5.2))), -20.0, 20.0)
	if Vector2(spawn_x, spawn_z).length() < 2.4:
		spawn_z = 3.8

	var pstate: Dictionary = {
		"peer_id": peer_id,
		"character_id": str(profile.get("character_id", "")),
		"name": str(profile.get("name", "Player%d" % peer_id)),
		"job": job,
		"level": level,
		"exp": int(profile.get("exp", 0)),
		"gold": int(profile.get("gold", 500)),
		"skill_points": sp,
		"learned_skills": learned.duplicate(),
		"life_skills": life_skills.duplicate(),
		"hp": max_hp,
		"max_hp": max_hp,
		"weapon": weapon,
		"pos": Vector3(spawn_x, 0.0, spawn_z),
		"vel_y": 0.0,
		"is_crouching": false,
		"yaw": 0.0,
		"move_input": Vector2.ZERO,
		"atk_cd": 0.0,
		"skill1_cd": 0.0,
		"heal_cd": 0.0,
		"ult_cd": 0.0,
		"gather_cd": 0.0
	}
	_server_players[peer_id] = pstate

	if peer_id != 1:
		for existing_id in _server_players.keys():
			if int(existing_id) != peer_id:
				var ep: Dictionary = _server_players[existing_id]
				rpc_id(peer_id, "_rpc_spawn_player", int(existing_id), ep["name"], ep["job"], ep["level"], ep["weapon"], ep["pos"])

	rpc("_rpc_spawn_player", peer_id, pstate["name"], pstate["job"], pstate["level"], pstate["weapon"], pstate["pos"])
	_rpc_spawn_player(peer_id, pstate["name"], pstate["job"], pstate["level"], pstate["weapon"], pstate["pos"])

	_send_private_stats(peer_id)
	_broadcast_system_chat("✨ %s (Lv.%d %s) が星降る大樹の都ソラリスへ到着しました！" % [pstate["name"], pstate["level"], str(jdata["name"]).split(" ")[0]])

@rpc("authority", "reliable")
func _rpc_spawn_player(peer_id: int, pname: String, job: String, level: int, weapon: String, pos: Vector3) -> void:
	if _player_avatars.has(peer_id):
		return
	var avatar := PlayerAvatar.new()
	avatar.name = "Player_%d" % peer_id
	var is_me: bool = (not is_dedicated_server and multiplayer.get_unique_id() == peer_id)
	avatar.setup(peer_id, pname, job, level, weapon, pos, is_me)
	_players_root.add_child(avatar)
	_player_avatars[peer_id] = avatar

@rpc("authority", "reliable")
func _rpc_despawn_player(peer_id: int) -> void:
	if _player_avatars.has(peer_id):
		var av: PlayerAvatar = _player_avatars[peer_id]
		av.queue_free()
		_player_avatars.erase(peer_id)

func _process(delta: float) -> void:
	if not is_active or multiplayer.multiplayer_peer == null:
		return

	if not is_dedicated_server:
		_local_move_sent_accum += delta
		var my_av := get_local_avatar()
		if my_av != null:
			my_av.is_crouching = _local_crouching
			# クライアント予測ジャンプ＆重力
			if my_av.target_pos.y > 0.0 or _local_vel_y > 0.0:
				_local_vel_y -= GRAVITY * delta
				my_av.target_pos.y += _local_vel_y * delta
				if my_av.target_pos.y <= 0.0:
					my_av.target_pos.y = 0.0
					_local_vel_y = 0.0

			if _current_move_vec.length() > 0.01:
				var jdata: Dictionary = GameData.JOBS.get(my_av.current_job, GameData.JOBS["warrior"])
				var crouch_mult: float = 0.55 if _local_crouching else 1.0
				var spd: float = float(jdata["move_speed"]) * _local_speed_mult * crouch_mult
				var step := Vector3(_current_move_vec.x, 0.0, _current_move_vec.y) * spd * delta
				var cur_y: float = my_av.target_pos.y
				my_av.target_pos = _clamp_world_pos(my_av.target_pos + step)
				my_av.target_pos.y = cur_y
				my_av.target_yaw = atan2(-_current_move_vec.x, -_current_move_vec.y)

		if _local_move_sent_accum >= 0.05:
			_local_move_sent_accum = 0.0
			if multiplayer.is_server():
				_apply_move_input_on_server(1, _current_move_vec, _local_crouching)
			else:
				rpc_id(1, "_rpc_client_move_input", _current_move_vec, _local_crouching)

	if multiplayer.is_server():
		_server_tick(delta)

@rpc("any_peer", "unreliable_ordered")
func _rpc_client_move_input(vec: Vector2, crouching: bool) -> void:
	if multiplayer.is_server():
		_apply_move_input_on_server(multiplayer.get_remote_sender_id(), vec.limit_length(1.0), crouching)

@rpc("any_peer", "reliable")
func _rpc_request_jump() -> void:
	if multiplayer.is_server():
		_handle_jump_on_server(multiplayer.get_remote_sender_id())

func _apply_move_input_on_server(peer_id: int, vec: Vector2, crouching: bool) -> void:
	if _server_players.has(peer_id):
		_server_players[peer_id]["move_input"] = vec
		_server_players[peer_id]["is_crouching"] = crouching

func _handle_jump_on_server(peer_id: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	var pos: Vector3 = p["pos"]
	# 地面にいるときのみジャンプ許可（空中無限ジャンプチート防止）
	if pos.y <= 0.05:
		p["vel_y"] = JUMP_VELOCITY
		p["is_crouching"] = false
		_broadcast_vfx(Vector3(pos.x, 0.0, pos.z), 0.75, Color(0.95, 0.95, 0.90))

func _clamp_world_pos(pos: Vector3) -> Vector3:
	var lim: float = GameData.WORLD_LIMIT
	var out := Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))
	var d_center := Vector2(out.x, out.z)
	if d_center.length() < 2.15:
		if d_center.length() < 0.01:
			d_center = Vector2(0.0, 1.0)
		var pushed := d_center.normalized() * 2.15
		out.x = pushed.x
		out.z = pushed.y
	# 広場北側の「星降る大樹」幹コライダー（中心 (0, -5.0), 半径1.4m）
	var d_tree := Vector2(out.x, out.z + 5.0)
	if d_tree.length() < 1.4:
		if d_tree.length() < 0.01:
			d_tree = Vector2(0.0, 1.0)
		var pushed_t := d_tree.normalized() * 1.4
		out.x = pushed_t.x
		out.z = -5.0 + pushed_t.y
	var d_pond := Vector2(out.x, out.z - 14.5)
	if d_pond.length() < 4.1:
		var pushed_p := d_pond.normalized() * 4.1
		out.x = pushed_p.x
		out.z = 14.5 + pushed_p.y
	return out

func _server_tick(delta: float) -> void:
	for pid in _server_players.keys():
		var p: Dictionary = _server_players[pid]
		p["atk_cd"] = maxf(0.0, float(p["atk_cd"]) - delta)
		p["skill1_cd"] = maxf(0.0, float(p["skill1_cd"]) - delta)
		p["heal_cd"] = maxf(0.0, float(p["heal_cd"]) - delta)
		p["ult_cd"] = maxf(0.0, float(p["ult_cd"]) - delta)
		p["gather_cd"] = maxf(0.0, float(p["gather_cd"]) - delta)

		var mv: Vector2 = p["move_input"]
		var is_crouch: bool = bool(p.get("is_crouching", false))
		var cur_pos: Vector3 = p["pos"]

		# サーバー権威の重力・ジャンプ物理更新
		var vy: float = float(p.get("vel_y", 0.0))
		if cur_pos.y > 0.0 or vy > 0.0:
			vy -= GRAVITY * delta
			cur_pos.y += vy * delta
			if cur_pos.y <= 0.0:
				cur_pos.y = 0.0
				vy = 0.0
			p["vel_y"] = vy

		if mv.length() > 0.02:
			var jdata: Dictionary = GameData.JOBS.get(p["job"], GameData.JOBS["warrior"])
			var crouch_mult: float = 0.55 if is_crouch else 1.0
			var spd: float = float(jdata["move_speed"]) * _calc_speed_mult(p["learned_skills"]) * crouch_mult
			var saved_y: float = cur_pos.y
			cur_pos = _clamp_world_pos(cur_pos + Vector3(mv.x, 0.0, mv.y) * spd * delta)
			cur_pos.y = saved_y
			p["yaw"] = atan2(-mv.x, -mv.y)

		p["pos"] = cur_pos

	_server_update_enemies(delta)

	_sync_accum += delta
	if _sync_accum >= 0.05:
		_sync_accum = 0.0
		var p_snap: Array = []
		for pid in _server_players.keys():
			var p: Dictionary = _server_players[pid]
			p_snap.append([int(pid), p["pos"], float(p["yaw"]), int(p["hp"]), int(p["max_hp"]), int(p["level"]), str(p["job"]), str(p["weapon"]), bool(p.get("is_crouching", false))])

		var e_snap: Array = []
		for sid in _server_enemies.keys():
			var e: Dictionary = _server_enemies[sid]
			e_snap.append([str(sid), e["pos"], int(e["hp"]), bool(e["alive"])])

		rpc("_rpc_world_snapshot", p_snap, e_snap)
		if not is_dedicated_server:
			_rpc_world_snapshot(p_snap, e_snap)

	_save_accum += delta
	if _save_accum >= 10.0:
		_save_accum = 0.0
		for pid in _server_players.keys():
			_save_character_to_backend(_server_players[pid])

@rpc("authority", "unreliable_ordered")
func _rpc_world_snapshot(p_snap: Array, e_snap: Array) -> void:
	if is_dedicated_server:
		return
	var my_id: int = multiplayer.get_unique_id()
	for entry in p_snap:
		var pid: int = int(entry[0])
		if _player_avatars.has(pid):
			var av: PlayerAvatar = _player_avatars[pid]
			var srv_pos: Vector3 = entry[1]
			var srv_crouch: bool = bool(entry[8]) if entry.size() > 8 else false
			if pid == my_id:
				if Vector2(av.target_pos.x - srv_pos.x, av.target_pos.z - srv_pos.z).length() < 1.6:
					srv_pos.x = lerpf(av.target_pos.x, srv_pos.x, 0.25)
					srv_pos.z = lerpf(av.target_pos.z, srv_pos.z, 0.25)
				if absf(av.target_pos.y - srv_pos.y) < 1.2:
					srv_pos.y = lerpf(av.target_pos.y, srv_pos.y, 0.25)
				srv_crouch = _local_crouching
			av.apply_state(srv_pos, float(entry[2]), int(entry[3]), int(entry[4]), int(entry[5]), str(entry[6]), str(entry[7]), srv_crouch)

	for e_entry in e_snap:
		var sid: String = str(e_entry[0])
		if _enemy_avatars.has(sid):
			var eav: EnemyAvatar = _enemy_avatars[sid]
			eav.apply_state(e_entry[1], int(e_entry[2]), bool(e_entry[3]))

func _server_update_enemies(delta: float) -> void:
	for sid in _server_enemies.keys():
		var e: Dictionary = _server_enemies[sid]
		var edata: Dictionary = e["data"]
		if not bool(e["alive"]):
			e["respawn_timer"] = float(e["respawn_timer"]) - delta
			if float(e["respawn_timer"]) <= 0.0:
				e["alive"] = true
				e["hp"] = int(e["max_hp"])
				e["pos"] = e["home_pos"]
				e["aoe_charging"] = false
			continue

		if bool(e["aoe_charging"]):
			e["aoe_timer"] = float(e["aoe_timer"]) - delta
			if float(e["aoe_timer"]) <= 0.0:
				e["aoe_charging"] = false
				e["aoe_cd"] = 6.5
				var radius: float = float(e["aoe_radius"])
				_broadcast_vfx(e["pos"], radius, Color(1.0, 0.28, 0.12))
				for pid in _server_players.keys():
					var p: Dictionary = _server_players[pid]
					if p["pos"].distance_to(e["pos"]) <= radius:
						_damage_player_on_server(int(pid), int(edata["attack"]) * 2)
			continue

		var nearest_pid: int = -1
		var nearest_dist: float = 999.0
		for pid in _server_players.keys():
			var p: Dictionary = _server_players[pid]
			# しゃがみ（隠密）中はモンスターの索敵範囲が半分以下になる！
			var aggro_range: float = 5.0 if bool(p.get("is_crouching", false)) else 11.5
			if p["pos"].distance_to(e["home_pos"]) <= aggro_range:
				var d: float = p["pos"].distance_to(e["pos"])
				if d < nearest_dist:
					nearest_dist = d
					nearest_pid = int(pid)

		if nearest_pid == -1:
			e["pos"] = e["pos"].move_toward(e["home_pos"], float(edata["speed"]) * 0.7 * delta)
			continue

		var target_p: Dictionary = _server_players[nearest_pid]
		var is_boss: bool = bool(edata.get("is_boss", false))

		if is_boss:
			e["aoe_cd"] = float(e["aoe_cd"]) - delta
			if float(e["aoe_cd"]) <= 0.0 and nearest_dist <= 5.5:
				e["aoe_charging"] = true
				e["aoe_timer"] = 2.0
				var r: float = float(e["aoe_radius"])
				rpc("_rpc_enemy_telegraph", str(sid), r, 2.0)
				if not is_dedicated_server:
					_rpc_enemy_telegraph(str(sid), r, 2.0)
				continue

		var stop_range: float = 2.2 if is_boss else 1.45
		if nearest_dist > stop_range:
			e["pos"] = e["pos"].move_toward(target_p["pos"], float(edata["speed"]) * delta)
		else:
			e["attack_cd"] = float(e["attack_cd"]) - delta
			if float(e["attack_cd"]) <= 0.0:
				e["attack_cd"] = 1.6
				var atk_target_pos: Vector3 = target_p["pos"]
				rpc("_rpc_enemy_attack", str(sid), atk_target_pos)
				if not is_dedicated_server:
					_rpc_enemy_attack(str(sid), atk_target_pos)
				_damage_player_on_server(nearest_pid, int(edata["attack"]))

@rpc("authority", "reliable")
func _rpc_enemy_telegraph(sid: String, radius: float, duration: float) -> void:
	if _enemy_avatars.has(sid):
		var eav: EnemyAvatar = _enemy_avatars[sid]
		eav.show_aoe_telegraph(radius, duration)

@rpc("authority", "reliable")
func _rpc_enemy_attack(sid: String, target_world_pos: Vector3) -> void:
	if _enemy_avatars.has(sid):
		var eav: EnemyAvatar = _enemy_avatars[sid]
		eav.play_attack(target_world_pos)

func _damage_player_on_server(peer_id: int, dmg: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	p["hp"] = maxi(0, int(p["hp"]) - dmg)
	rpc("_rpc_player_popup", peer_id, "-%d" % dmg, Color(1.0, 0.32, 0.32))
	if not is_dedicated_server:
		_rpc_player_popup(peer_id, "-%d" % dmg, Color(1.0, 0.32, 0.32))

	if int(p["hp"]) <= 0:
		p["hp"] = int(p["max_hp"])
		p["pos"] = Vector3(0.0, 0.0, 3.8)
		_broadcast_system_chat("%s は力尽き、星降る大樹の広場へ帰還しました。" % str(p["name"]))
	_send_private_stats(peer_id)

## ================== アクション要求（クライアント → サーバー） ==================

func request_basic_attack() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_attack_on_server(1, 0)
	else: rpc_id(1, "_rpc_request_attack", 0)

func request_skill_1() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_attack_on_server(1, 1)
	else: rpc_id(1, "_rpc_request_attack", 1)

func request_ultimate_skill() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_attack_on_server(1, 2)
	else: rpc_id(1, "_rpc_request_attack", 2)

func request_heal_skill() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_heal_on_server(1)
	else: rpc_id(1, "_rpc_request_heal")

func request_gather_or_fish() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_gather_on_server(1)
	else: rpc_id(1, "_rpc_request_gather")

func request_change_job(new_job: String) -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_job_change_on_server(1, new_job)
	else: rpc_id(1, "_rpc_request_job_change", new_job)

func request_update_weapon(weapon_id: String) -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_weapon_change_on_server(1, weapon_id)
	else: rpc_id(1, "_rpc_request_weapon_change", weapon_id)

func request_sync_skills(learned_skills: Dictionary, sp: int) -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_sync_skills_on_server(1, learned_skills, sp)
	else: rpc_id(1, "_rpc_sync_skills", learned_skills, sp)

## 取引所の売買などでDB側の所持金が変わったときに、ゾーンサーバーへ再読み込みを頼む
func request_sync_gold() -> void:
	if not is_active: return
	if multiplayer.is_server(): _handle_sync_gold_on_server(1)
	else: rpc_id(1, "_rpc_request_sync_gold")

func send_chat(message: String) -> void:
	var clean := message.strip_edges().left(80)
	if clean.is_empty() or not is_active: return
	if multiplayer.is_server(): _handle_chat_on_server(1, clean)
	else: rpc_id(1, "_rpc_send_chat", clean)

@rpc("any_peer", "reliable")
func _rpc_request_attack(mode: int) -> void:
	if multiplayer.is_server(): _handle_attack_on_server(multiplayer.get_remote_sender_id(), mode)

@rpc("any_peer", "reliable")
func _rpc_request_heal() -> void:
	if multiplayer.is_server(): _handle_heal_on_server(multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func _rpc_request_gather() -> void:
	if multiplayer.is_server(): _handle_gather_on_server(multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func _rpc_request_job_change(new_job: String) -> void:
	if multiplayer.is_server(): _handle_job_change_on_server(multiplayer.get_remote_sender_id(), new_job)

@rpc("any_peer", "reliable")
func _rpc_request_weapon_change(weapon_id: String) -> void:
	if multiplayer.is_server(): _handle_weapon_change_on_server(multiplayer.get_remote_sender_id(), weapon_id)

@rpc("any_peer", "reliable")
func _rpc_sync_skills(learned_skills: Dictionary, sp: int) -> void:
	if multiplayer.is_server(): _handle_sync_skills_on_server(multiplayer.get_remote_sender_id(), learned_skills, sp)

@rpc("any_peer", "reliable")
func _rpc_request_sync_gold() -> void:
	if multiplayer.is_server(): _handle_sync_gold_on_server(multiplayer.get_remote_sender_id())

@rpc("any_peer", "reliable")
func _rpc_send_chat(message: String) -> void:
	if multiplayer.is_server(): _handle_chat_on_server(multiplayer.get_remote_sender_id(), message.strip_edges().left(80))

## mode: 0 = 通常攻撃, 1 = 職業スキル1, 2 = ツリー解放奥義スキル3
func _handle_attack_on_server(peer_id: int, mode: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	var jdata: Dictionary = GameData.JOBS.get(p["job"], GameData.JOBS["warrior"])
	var wdata: Dictionary = GameData.WEAPONS.get(p["weapon"], GameData.WEAPONS["iron_sword"])
	var learned: Dictionary = p["learned_skills"]
	var cd_mult: float = _calc_cd_mult(learned)

	if mode == 2:
		if int(learned.get("ult_unlock", 0)) < 1:
			_send_private_notice(peer_id, "🔒 奥義を使うには [K] スキルツリーで『🌟 職業固有・奥義解放』を習得してください！")
			return
		if float(p["ult_cd"]) > 0.0:
			return
		p["ult_cd"] = 7.5 * cd_mult
	elif mode == 1:
		if float(p["skill1_cd"]) > 0.0:
			return
		p["skill1_cd"] = float(jdata["skill1_cooldown"]) * cd_mult
	else:
		if float(p["atk_cd"]) > 0.0:
			return
		p["atk_cd"] = 0.50 * cd_mult

	rpc("_rpc_play_swing", peer_id)
	if not is_dedicated_server:
		_rpc_play_swing(peer_id)

	var atk_mult: float = 1.0 + float(int(learned.get("atk_1", 0))) * 0.15
	var skill_mult: float = 1.0 + float(int(learned.get("master_atk", 0))) * 0.30
	var heal_mult: float = 1.0 + float(int(learned.get("master_sup", 0))) * 0.25

	var base_atk: float = float(int(jdata["attack_power"]) + int(wdata["power"]) + (int(p["level"]) - 1) * 5) * atk_mult
	var dmg: int = int(base_atk)
	var reach: float = float(jdata["attack_range"])
	var center: Vector3 = p["pos"]
	var fwd := Vector3(-sin(float(p["yaw"])), 0.0, -cos(float(p["yaw"])))

	if mode == 2:
		dmg = int((float(jdata["ult_power"]) + base_atk * 0.7) * skill_mult)
		reach = float(jdata["ult_radius"])
		var ult_col: Color = jdata["ult_color"]
		var ult_name: String = str(jdata["ult_name"])
		rpc("_rpc_player_popup", peer_id, "🌟 奥義『%s』!!" % ult_name, ult_col)
		if not is_dedicated_server:
			_rpc_player_popup(peer_id, "🌟 奥義『%s』!!" % ult_name, ult_col)
		# 多段リングの豪華奥義エフェクト！
		_broadcast_vfx(center, reach, ult_col)
		_broadcast_vfx(center + Vector3(0.0, 0.35, 0.0), reach * 0.65, Color(1.0, 0.98, 0.80))

		# 回復付き奥義（神官・重騎士・召喚士・料理人・農家・陰陽師など）の味方全体回復！
		var ult_heal_base: int = int(jdata.get("ult_heal", 0))
		if ult_heal_base > 0:
			var h_amt: int = int(float(ult_heal_base + int(p["level"]) * 8) * heal_mult)
			for ally_id in _server_players.keys():
				var ally: Dictionary = _server_players[ally_id]
				if ally["pos"].distance_to(center) <= reach + 1.0:
					ally["hp"] = mini(int(ally["max_hp"]), int(ally["hp"]) + h_amt)
					rpc("_rpc_player_popup", int(ally_id), "+%d HP" % h_amt, Color(0.35, 1.0, 0.50))
					if not is_dedicated_server:
						_rpc_player_popup(int(ally_id), "+%d HP" % h_amt, Color(0.35, 1.0, 0.50))
					_send_private_stats(int(ally_id))
	elif mode == 1:
		dmg = int((float(jdata["skill1_power"]) + base_atk * 0.5) * skill_mult)
		reach = float(jdata["skill1_radius"])
		if float(jdata["attack_range"]) >= 5.0:
			center = p["pos"] + fwd * 3.0
		_broadcast_vfx(center, reach, jdata["color"])
	else:
		_broadcast_vfx(p["pos"] + fwd * minf(2.2, reach * 0.6), 1.15, Color(1.0, 0.92, 0.55))

	for sid in _server_enemies.keys():
		var e: Dictionary = _server_enemies[sid]
		if not bool(e["alive"]):
			continue
		var extra_r: float = 1.3 if bool(e["data"].get("is_boss", false)) else 0.65
		if e["pos"].distance_to(center) <= reach + extra_r:
			var final_dmg: int = dmg + randi_range(-3, 5)
			e["hp"] = maxi(0, int(e["hp"]) - final_dmg)
			var dcol: Color = Color(1.0, 0.55, 0.95) if mode == 2 else (Color(1.0, 0.85, 0.25) if mode == 1 else Color(1.0, 1.0, 1.0))
			rpc("_rpc_enemy_popup", str(sid), "-%d" % final_dmg, dcol)
			if not is_dedicated_server:
				_rpc_enemy_popup(str(sid), "-%d" % final_dmg, dcol)

			if int(e["hp"]) <= 0:
				e["alive"] = false
				e["aoe_charging"] = false
				e["aoe_timer"] = 0.0
				e["respawn_timer"] = 12.0 if bool(e["data"].get("is_boss", false)) else 6.0
				_reward_enemy_kill(peer_id, e["data"], e["pos"])
			if mode == 0:
				break

func _reward_enemy_kill(killer_id: int, edata: Dictionary, death_pos: Vector3) -> void:
	for pid in _server_players.keys():
		var p: Dictionary = _server_players[pid]
		if int(pid) == killer_id or p["pos"].distance_to(death_pos) <= 14.0:
			_grant_reward_to_player(int(pid), str(edata["drop_item"]), 1, int(edata["exp"]), int(edata["gold"]), "%s 討伐！" % str(edata["name"]), "", 0)

	if bool(edata.get("is_boss", false)):
		_broadcast_system_chat("🏆 レイドボス『%s』を討伐！共闘メンバー全員に古代ゴーレム核を支給！" % str(edata["name"]))

func _handle_heal_on_server(peer_id: int) -> void:
	if not _server_players.has(peer_id):
		return
	var caster: Dictionary = _server_players[peer_id]
	if float(caster["heal_cd"]) > 0.0:
		return
	var learned: Dictionary = caster["learned_skills"]
	caster["heal_cd"] = 5.0 * _calc_cd_mult(learned)
	var heal_mult: float = 1.0 + float(int(learned.get("master_sup", 0))) * 0.25
	_broadcast_vfx(caster["pos"], 4.4, Color(0.25, 0.95, 0.45))

	for pid in _server_players.keys():
		var target_p: Dictionary = _server_players[pid]
		if target_p["pos"].distance_to(caster["pos"]) <= 4.4:
			var heal_amt: int = int(float(45 + int(caster["level"]) * 6) * heal_mult)
			target_p["hp"] = mini(int(target_p["max_hp"]), int(target_p["hp"]) + heal_amt)
			rpc("_rpc_player_popup", int(pid), "+%d HP" % heal_amt, Color(0.35, 1.0, 0.48))
			if not is_dedicated_server:
				_rpc_player_popup(int(pid), "+%d HP" % heal_amt, Color(0.35, 1.0, 0.48))
			_send_private_stats(int(pid))

func _handle_gather_on_server(peer_id: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	if float(p["gather_cd"]) > 0.0:
		return

	var best_spot: Dictionary = {}
	var best_dist: float = 3.8
	for spot in GameData.GATHER_SPOTS:
		var d: float = p["pos"].distance_to(spot["pos"])
		if d <= best_dist:
			best_dist = d
			best_spot = spot

	if best_spot.is_empty():
		_send_private_notice(peer_id, "近くに採集・釣りスポットがありません（木・鉱脈・南の釣り池に近づいてEキー）")
		return

	p["gather_cd"] = 1.3
	rpc("_rpc_play_swing", peer_id)
	if not is_dedicated_server:
		_rpc_play_swing(peer_id)

	var stype: String = str(best_spot["type"])
	var life_cat: String = str(best_spot.get("life_cat", "woodcutting"))
	var life_info: Dictionary = p["life_skills"].get(life_cat, {"level": 1})
	var life_lv: int = int(life_info.get("level", 1))

	# 生活職（農家・鍛冶屋・釣り師）または熟練度レベルによる2倍ドロップ（豊作ボーナス）判定！
	var bonus_chance: float = float(life_lv) * 0.08
	if (life_cat == "woodcutting" and p["job"] == "farmer") or (life_cat == "mining" and p["job"] == "blacksmith") or (life_cat == "fishing" and p["job"] == "angler"):
		bonus_chance += 0.25
	var qty: int = 2 if randf() < bonus_chance else 1

	var icon: String = "🎣" if stype == "fish" else ("⛏" if stype == "ore" else "🌲")
	var msg: String = "%s %s ×%d%s" % [icon, str(best_spot["item_name"]), qty, (" ✨豊作!" if qty > 1 else " GET!")]
	_broadcast_vfx(best_spot["pos"], 1.6, Color(0.35, 0.85, 1.0) if stype == "fish" else Color(0.95, 0.80, 0.30))
	_grant_reward_to_player(peer_id, str(best_spot["item_id"]), qty, 22, 12 * qty, msg, life_cat, 24)

func _grant_reward_to_player(peer_id: int, item_id: String, qty: int, exp_gain: int, gold_gain: int, popup_msg: String, life_cat: String, life_exp: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	p["exp"] = int(p["exp"]) + exp_gain
	p["gold"] = int(p["gold"]) + gold_gain
	var leveled_up: bool = false
	while int(p["exp"]) >= int(p["level"]) * 100:
		p["exp"] = int(p["exp"]) - int(p["level"]) * 100
		p["level"] = int(p["level"]) + 1
		p["skill_points"] = int(p["skill_points"]) + 2
		leveled_up = true

	if leveled_up:
		p["max_hp"] = _calc_max_hp(p["job"], int(p["level"]), p["learned_skills"])
		p["hp"] = int(p["max_hp"])
		_broadcast_vfx(p["pos"], 2.8, Color(1.0, 0.92, 0.25))
		_broadcast_system_chat("🎉 %s が Lv.%d にレベルアップ！（SP +2 獲得！）" % [str(p["name"]), int(p["level"])])

	rpc("_rpc_player_popup", peer_id, popup_msg, Color(0.55, 0.95, 1.0))
	if not is_dedicated_server:
		_rpc_player_popup(peer_id, popup_msg, Color(0.55, 0.95, 1.0))
	_send_private_stats(peer_id)

	var cid: String = str(p.get("character_id", ""))
	if not cid.is_empty():
		_post_backend_json("/api/inventory/grant", {
			"character_id": cid,
			"item_id": item_id,
			"quantity": qty,
			"exp": exp_gain,
			"gold": gold_gain,
			"life_category": life_cat,
			"life_exp": life_exp
		}, func(res: Dictionary) -> void:
			if _server_players.has(peer_id) and res.has("life_skills") and res["life_skills"] is Dictionary:
				_server_players[peer_id]["life_skills"] = res["life_skills"]
				var lr: Variant = res.get("life_result", null)
				if lr is Dictionary and bool(lr.get("leveled_up", false)):
					var cname: String = str(GameData.LIFE_SKILL_META.get(life_cat, {}).get("name", life_cat))
					_send_private_notice(peer_id, "🌱 生活熟練度UP！ %s が Lv.%d になりました！" % [cname, int(lr.get("level", 2))])
			if peer_id == 1 and not is_dedicated_server:
				inventory_refresh_requested.emit()
			else:
				rpc_id(peer_id, "_rpc_notify_inventory_changed")
			var saved: Variant = res.get("character", null)
			if saved is Dictionary:
				_apply_backend_gold(p, int(saved.get("gold", p["gold"])))
		, func() -> void:
			if _is_current_player(p):
				_send_private_notice(peer_id, "⚠ セーブ用サーバーにつながらず、今の報酬は保存できませんでした。")
		)

func _handle_job_change_on_server(peer_id: int, new_job: String) -> void:
	if not _server_players.has(peer_id) or not GameData.JOBS.has(new_job):
		return
	var p: Dictionary = _server_players[peer_id]
	if p["job"] == new_job:
		return
	p["job"] = new_job
	var jdata: Dictionary = GameData.JOBS[new_job]
	p["max_hp"] = _calc_max_hp(new_job, int(p["level"]), p["learned_skills"])
	p["hp"] = int(p["max_hp"])
	p["weapon"] = str(jdata["default_weapon"])
	_save_character_to_backend(p)
	_send_private_stats(peer_id)
	_broadcast_vfx(p["pos"], 2.0, jdata["color"])
	_broadcast_system_chat("✨ %s がジョブクリスタルで『%s』に転職しました！" % [str(p["name"]), str(jdata["name"])])

func _handle_weapon_change_on_server(peer_id: int, weapon_id: String) -> void:
	if not _server_players.has(peer_id) or not GameData.WEAPONS.has(weapon_id):
		return
	_server_players[peer_id]["weapon"] = weapon_id
	_send_private_stats(peer_id)

func _handle_sync_skills_on_server(peer_id: int, learned_skills: Dictionary, sp: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	p["learned_skills"] = learned_skills.duplicate()
	p["skill_points"] = sp
	p["max_hp"] = _calc_max_hp(p["job"], int(p["level"]), p["learned_skills"])
	p["hp"] = mini(int(p["hp"]), int(p["max_hp"]))
	_send_private_stats(peer_id)

func _handle_sync_gold_on_server(peer_id: int) -> void:
	if _server_players.has(peer_id):
		_save_character_to_backend(_server_players[peer_id])

## 通信中に切断・再接続していないかを確認する（内容ではなく同じ実体かどうかで比べる）
func _is_current_player(p: Dictionary) -> bool:
	return is_same(_server_players.get(p["peer_id"], null), p)

## 所持金はDBが正。ゾーン側の値はDBの応答に合わせる
func _apply_backend_gold(p: Dictionary, gold: int) -> void:
	if _is_current_player(p) and int(p["gold"]) != gold:
		p["gold"] = gold
		_send_private_stats(int(p["peer_id"]))

func _handle_chat_on_server(peer_id: int, message: String) -> void:
	if not _server_players.has(peer_id):
		return
	var sender_name: String = str(_server_players[peer_id]["name"])
	rpc("_rpc_receive_chat", peer_id, sender_name, message, false)
	if not is_dedicated_server:
		_rpc_receive_chat(peer_id, sender_name, message, false)

func _broadcast_system_chat(message: String) -> void:
	rpc("_rpc_receive_chat", 0, "SYSTEM", message, true)
	if not is_dedicated_server:
		_rpc_receive_chat(0, "SYSTEM", message, true)

func _send_private_notice(peer_id: int, msg: String) -> void:
	if peer_id == 1 and not is_dedicated_server:
		chat_received.emit("INFO", msg, true)
	else:
		rpc_id(peer_id, "_rpc_private_notice", msg)

@rpc("authority", "reliable")
func _rpc_receive_chat(sender_peer_id: int, sender_name: String, message: String, is_system: bool) -> void:
	if is_dedicated_server:
		return
	chat_received.emit(sender_name, message, is_system)
	if not is_system and _player_avatars.has(sender_peer_id):
		var av: PlayerAvatar = _player_avatars[sender_peer_id]
		av.show_chat_bubble(message)

@rpc("authority", "reliable")
func _rpc_play_swing(peer_id: int) -> void:
	if _player_avatars.has(peer_id):
		var av: PlayerAvatar = _player_avatars[peer_id]
		av.play_attack_swing()

@rpc("authority", "reliable")
func _rpc_player_popup(peer_id: int, text: String, col: Color) -> void:
	if _player_avatars.has(peer_id):
		var av: PlayerAvatar = _player_avatars[peer_id]
		av.spawn_floating_text(text, col)

@rpc("authority", "reliable")
func _rpc_enemy_popup(sid: String, text: String, col: Color) -> void:
	if _enemy_avatars.has(sid):
		var eav: EnemyAvatar = _enemy_avatars[sid]
		eav.spawn_damage_text(text, col)

func _broadcast_vfx(pos: Vector3, radius: float, col: Color) -> void:
	rpc("_rpc_spawn_vfx", pos, radius, col)
	if not is_dedicated_server:
		_rpc_spawn_vfx(pos, radius, col)

@rpc("authority", "unreliable")
func _rpc_spawn_vfx(pos: Vector3, radius: float, col: Color) -> void:
	if is_dedicated_server:
		return
	var ring := MeshInstance3D.new()
	var c_mesh := CylinderMesh.new()
	c_mesh.top_radius = 1.0
	c_mesh.bottom_radius = 1.0
	c_mesh.height = 0.08
	ring.mesh = c_mesh
	ring.position = pos + Vector3(0.0, 0.18, 0.0)
	ring.scale = Vector3(0.2, 1.0, 0.2)
	var mat := WorldBuilder.make_mat(col, 0.3, col * 0.85, 0.70)
	ring.material_override = mat
	_effects_root.add_child(ring)

	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(radius, 1.0, radius), 0.34)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.38)
	tw.tween_callback(ring.queue_free)

func _send_private_stats(peer_id: int) -> void:
	if not _server_players.has(peer_id):
		return
	var p: Dictionary = _server_players[peer_id]
	var payload: Dictionary = {
		"name": p["name"],
		"job": p["job"],
		"level": p["level"],
		"exp": p["exp"],
		"next_exp": int(p["level"]) * 100,
		"gold": p["gold"],
		"skill_points": int(p["skill_points"]),
		"learned_skills": p["learned_skills"],
		"speed_mult": _calc_speed_mult(p["learned_skills"]),
		"hp": p["hp"],
		"max_hp": p["max_hp"],
		"weapon": p["weapon"]
	}
	if peer_id == 1 and not is_dedicated_server:
		_local_speed_mult = float(payload["speed_mult"])
		local_stats_updated.emit(payload)
	else:
		rpc_id(peer_id, "_rpc_update_private_stats", payload)

@rpc("authority", "reliable")
func _rpc_update_private_stats(payload: Dictionary) -> void:
	_local_speed_mult = float(payload.get("speed_mult", 1.0))
	local_stats_updated.emit(payload)

@rpc("authority", "reliable")
func _rpc_notify_inventory_changed() -> void:
	inventory_refresh_requested.emit()

@rpc("authority", "reliable")
func _rpc_private_notice(msg: String) -> void:
	chat_received.emit("INFO", msg, true)

func _save_character_to_backend(p: Dictionary) -> void:
	var cid: String = str(p.get("character_id", ""))
	if cid.is_empty():
		return
	var pos: Vector3 = p["pos"]
	_post_backend_json("/api/character/save", {
		"character_id": cid,
		"current_job": p["job"],
		"pos_x": pos.x,
		"pos_z": pos.z
	}, func(res: Dictionary) -> void:
		_apply_backend_gold(p, int(res.get("gold", p["gold"])))
	)

func _post_backend_json(api_path: String, payload: Dictionary, callback: Callable, on_failed: Callable = Callable()) -> void:
	var http := HTTPRequest.new()
	http.timeout = 5.0
	add_child(http)
	http.request_completed.connect(func(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		if response_code >= 200 and response_code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if parsed is Dictionary and callback.is_valid():
				callback.call(parsed)
		elif on_failed.is_valid():
			on_failed.call()
		http.queue_free()
	)
	var headers := PackedStringArray(["Content-Type: application/json"])
	http.request(backend_url + api_path, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
