extends Node
## エテルニア・ライフ・オンライン — メインエントリポイント

@onready var zone_world: ZoneWorld = $ZoneWorld
@onready var camera: QuarterViewCamera = $QuarterViewCamera
@onready var hud: HudController = $HUD

var _login_layer: CanvasLayer
var _name_edit: LineEdit
var _job_option: OptionButton
var _job_keys: Array = []
var _host_edit: LineEdit
var _status_lbl: Label
var _offline_btn: Button
var _login_pending: bool = false

var _backend_url: String = GameData.DEFAULT_BACKEND_URL
var _server_port: int = GameData.DEFAULT_SERVER_PORT

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var all_args := OS.get_cmdline_args()

	var is_server_mode: bool = ("--server" in args) or ("--server" in all_args) or (DisplayServer.get_name() == "headless" and not ("--check-only" in args) and not ("--smoke-test" in args))
	var auto_join_name: String = ""
	var auto_job: String = "warrior"

	for a in args:
		if a.begins_with("--player="):
			auto_join_name = a.trim_prefix("--player=")
		elif a.begins_with("--job="):
			auto_job = a.trim_prefix("--job=")

	if "--check-only" in args:
		print("[CheckOnly] Eternia Scene & Scripts compiled cleanly!")
		get_tree().quit(0)
		return

	if is_server_mode:
		zone_world.start_dedicated_server(_server_port, _backend_url)
		return

	_build_login_screen()

	zone_world.connection_established.connect(func() -> void:
		if _login_layer != null:
			_login_layer.visible = false
	)
	zone_world.connection_failed_msg.connect(func(msg: String) -> void:
		if _status_lbl != null:
			_status_lbl.text = "⚠ " + msg
	)

	if not auto_join_name.is_empty():
		_name_edit.text = auto_join_name
		_login_and_enter(false, auto_job)
		if "--smoke-test" in args:
			_run_smoke_test_sequence(auto_join_name)

func _run_smoke_test_sequence(bot_name: String) -> void:
	await get_tree().create_timer(1.5).timeout
	if not zone_world.is_active:
		push_error("[SmokeTest] Failed to connect for " + bot_name)
		get_tree().quit(1)
		return
	zone_world.set_move_input(Vector2(0.0, -1.0))
	zone_world.request_jump()
	zone_world.send_chat("こんにちは！%s ジャンプ＆しゃがみテスト！" % bot_name)
	await get_tree().create_timer(0.5).timeout
	zone_world.set_crouch_input(true)
	await get_tree().create_timer(0.3).timeout
	zone_world.set_crouch_input(false)
	zone_world.set_move_input(Vector2.ZERO)
	# 全職業GLB武器・頭装備切替テスト（archer -> paladin -> chef -> onmyoji -> magitech -> samurai）
	for test_job in ["archer", "paladin", "chef", "onmyoji", "magitech", "samurai"]:
		zone_world.request_change_job(test_job)
		await get_tree().create_timer(0.12).timeout
	zone_world.request_sync_skills({"atk_1": 1, "ult_unlock": 1}, 0)
	await get_tree().create_timer(0.3).timeout
	zone_world.request_basic_attack()
	zone_world.request_skill_1()
	zone_world.request_ultimate_skill()
	zone_world.request_heal_skill()
	await get_tree().create_timer(0.8).timeout
	var count: int = zone_world._player_avatars.size()
	print("[SmokeTest] PASS (%s): Active=%s, SyncedPlayersInWorld=%d" % [bot_name, str(zone_world.is_active), count])
	get_tree().quit(0)

func _process(_delta: float) -> void:
	if camera != null and zone_world != null and zone_world.is_active:
		var av := zone_world.get_local_avatar()
		if av != null:
			camera.target_node = av

func _build_login_screen() -> void:
	_login_layer = CanvasLayer.new()
	add_child(_login_layer)

	# キービジュアル背景（ソラリスの街イラストを全画面に表示！）
	if ResourceLoader.exists("res://assets/ui/title_bg.webp"):
		var bg_tex := load("res://assets/ui/title_bg.webp")
		if bg_tex is Texture2D:
			var bg := TextureRect.new()
			bg.texture = bg_tex
			bg.set_anchors_preset(Control.PRESET_FULL_RECT)
			bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			_login_layer.add_child(bg)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.16, 0.86)
	style.border_color = Color(0.95, 0.82, 0.42, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-265, -210)
	panel.custom_minimum_size = Vector2(530, 420)
	_login_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "✨ エテルニア・ライフ・オンライン ✨\n— 星降る大樹と多文化の都（全16職業・自由転職MMORPG）—"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = Color(1.0, 0.94, 0.65)
	vbox.add_child(title)

	var n_lbl := Label.new()
	n_lbl.text = "キャラクター名（同じ名前でSQLiteから続きを自動ロード）："
	vbox.add_child(n_lbl)

	_name_edit = LineEdit.new()
	_name_edit.text = "Hero_%d" % randi_range(10, 99)
	vbox.add_child(_name_edit)

	var j_lbl := Label.new()
	j_lbl.text = "初期ジョブ選択（新規キャラクターのみ。ゲーム内 [Kキー] で全16職にいつでも自由転職可能）："
	vbox.add_child(j_lbl)

	_job_option = OptionButton.new()
	_job_keys.clear()
	var idx: int = 0
	for jkey in GameData.JOBS.keys():
		var jd: Dictionary = GameData.JOBS[jkey]
		_job_option.add_item("%s — %s" % [str(jd["name"]), str(jd["role"])], idx)
		_job_keys.append(str(jkey))
		idx += 1
	vbox.add_child(_job_option)

	var h_lbl := Label.new()
	h_lbl.text = "ワールドサーバー接続先："
	vbox.add_child(h_lbl)

	_host_edit = LineEdit.new()
	_host_edit.text = "127.0.0.1"
	vbox.add_child(_host_edit)

	var join_btn := Button.new()
	join_btn.text = "🌐 マルチプレイサーバーに接続してソラリスへ！"
	join_btn.custom_minimum_size = Vector2(0, 44)
	join_btn.pressed.connect(func() -> void:
		_login_and_enter(false, _selected_job_key())
	)
	vbox.add_child(join_btn)

	var solo_btn := Button.new()
	solo_btn.text = "🏠 この画面をホストサーバーにしてすぐ遊ぶ（単体起動用）"
	solo_btn.custom_minimum_size = Vector2(0, 38)
	solo_btn.pressed.connect(func() -> void:
		_login_and_enter(true, _selected_job_key())
	)
	vbox.add_child(solo_btn)

	# セーブ用サーバーにつながらなかったときだけ表示する
	_offline_btn = Button.new()
	_offline_btn.text = "⚠ 保存なしで遊ぶ（進行状況は残りません）"
	_offline_btn.custom_minimum_size = Vector2(0, 38)
	_offline_btn.visible = false
	vbox.add_child(_offline_btn)

	_status_lbl = Label.new()
	_status_lbl.text = "準備完了！背景に『星降る大樹の広場』が見えています。"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.modulate = Color(0.8, 0.95, 1.0)
	vbox.add_child(_status_lbl)

func _selected_job_key() -> String:
	var sel: int = _job_option.selected
	if sel >= 0 and sel < _job_keys.size():
		return str(_job_keys[sel])
	return "warrior"

func _show_login_failure(as_listen_host: bool, job_key: String, pname: String, reason: String) -> void:
	_login_pending = false
	_status_lbl.text = "⚠ %s\nこのまま始めると進行状況は保存されません。もう一度接続するか、「保存なしで遊ぶ」を選んでください。" % reason
	for c in _offline_btn.pressed.get_connections():
		_offline_btn.pressed.disconnect(c["callable"])
	_offline_btn.pressed.connect(func() -> void:
		_offline_btn.visible = false
		_enter_world(as_listen_host, _make_new_profile(pname, job_key))
		hud._on_chat_received("SYSTEM", "⚠ 保存なしで遊んでいます。進行状況は保存されません。", true)
	)
	_offline_btn.visible = true

func _make_new_profile(pname: String, job_key: String) -> Dictionary:
	var jdef: Dictionary = GameData.JOBS.get(job_key, GameData.JOBS["warrior"])
	return {
		"character_id": "",
		"name": pname,
		"current_job": job_key,
		"level": 1,
		"exp": 0,
		"gold": 500,
		"skill_points": 2,
		"learned_skills": {},
		"life_skills": {},
		"equipped_weapon": str(jdef["default_weapon"]),
		"pos_x": randf_range(-2.2, 2.2),
		"pos_z": 4.0
	}

func _login_and_enter(as_listen_host: bool, job_key: String) -> void:
	if _login_pending:
		return
	_login_pending = true
	_offline_btn.visible = false
	var pname: String = _name_edit.text.strip_edges()
	if pname.is_empty():
		pname = "Adventurer"
	if _status_lbl != null:
		_status_lbl.text = "バックエンドDBサーバーでキャラクター認証中..."

	var http := HTTPRequest.new()
	add_child(http)
	http.timeout = 3.0
	http.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		var profile: Dictionary = _make_new_profile(pname, job_key)

		if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if parsed is Dictionary and bool(parsed.get("ok", false)):
				var c: Dictionary = parsed["character"]
				profile["character_id"] = str(c.get("id", ""))
				profile["name"] = str(c.get("name", pname))
				profile["current_job"] = str(c.get("current_job", job_key))
				profile["level"] = int(c.get("level", 1))
				profile["exp"] = int(c.get("exp", 0))
				profile["gold"] = int(c.get("gold", 500))
				profile["skill_points"] = int(c.get("skill_points", 2))
				if c.get("learned_skills", {}) is Dictionary:
					profile["learned_skills"] = c["learned_skills"]
				if parsed.get("life_skills", {}) is Dictionary:
					profile["life_skills"] = parsed["life_skills"]
				profile["pos_x"] = float(c.get("pos_x", 0.0))
				profile["pos_z"] = float(c.get("pos_z", 4.0))
				var loaded_jdef: Dictionary = GameData.JOBS.get(profile["current_job"], GameData.JOBS["warrior"])
				profile["equipped_weapon"] = str(loaded_jdef["default_weapon"])
				for inv_item in parsed.get("inventory", []):
					if int(inv_item.get("is_equipped", 0)) == 1:
						profile["equipped_weapon"] = str(inv_item.get("item_id", profile["equipped_weapon"]))

		http.queue_free()
		if str(profile["character_id"]).is_empty():
			_show_login_failure(as_listen_host, job_key, pname, "セーブ用サーバーからキャラクターを読み込めませんでした。")
			return
		_login_pending = false
		_enter_world(as_listen_host, profile)
	)

	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := http.request(_backend_url + "/api/auth/login", headers, HTTPClient.METHOD_POST, JSON.stringify({"name": pname, "job": job_key}))
	if err != OK:
		http.queue_free()
		_show_login_failure(as_listen_host, job_key, pname, "セーブ用サーバーに接続できませんでした。")

func _enter_world(as_listen_host: bool, profile: Dictionary) -> void:
	var cid: String = str(profile.get("character_id", ""))
	hud.bind_world(zone_world, _backend_url, cid)
	if as_listen_host:
		var err := zone_world.start_listen_host(_server_port, _backend_url, profile)
		if err != OK and _status_lbl != null:
			_status_lbl.text = "⚠ 既にポート %d でサーバーが起動中です。『マルチプレイサーバーに接続』を押してください！" % _server_port
	else:
		var host: String = _host_edit.text.strip_edges() if _host_edit != null else "127.0.0.1"
		zone_world.join_remote_server(host, _server_port, _backend_url, profile)
