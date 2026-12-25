class_name HudController
extends CanvasLayer
## エテルニア・ライフ・オンライン — PC＆スマホ両対応クロスプラットフォームHUD
## ステータス・頭上チャット・16職業自由転職・SPスキルツリー・5大生活熟練度・インベントリ/クラフト/取引所を統合！

var zone_world: ZoneWorld = null
var backend_url: String = GameData.DEFAULT_BACKEND_URL
var character_id: String = ""

var _root_ui: Control
var _stats_label: Label
var _hp_bar: ProgressBar
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _touch_layer: Control
var _stick_base: Panel
var _stick_knob: Panel

var _skill1_btn: Button
var _ult_btn: Button
var _crouch_btn: Button
var _crouch_toggled: bool = false

# インベントリ・クラフト・マーケット画面
var _bag_panel: PanelContainer
var _inv_list_box: VBoxContainer
var _craft_list_box: VBoxContainer
var _market_list_box: VBoxContainer
var _bag_status_lbl: Label

# ジョブ・スキルツリー・生活熟練度画面
var _growth_panel: PanelContainer
var _sp_header_lbl: Label
var _growth_status_lbl: Label
var _skill_tree_box: VBoxContainer
var _life_skill_box: VBoxContainer

var _current_job: String = "warrior"
var _current_sp: int = 2
var _learned_skills: Dictionary = {}
var _life_skills: Dictionary = {}

var _stick_dragging: bool = false
var _stick_vector: Vector2 = Vector2.ZERO
var _mobile_ui_enabled: bool = false

func _ready() -> void:
	_mobile_ui_enabled = DisplayServer.is_touchscreen_available()
	_build_hud()

func bind_world(p_world: ZoneWorld, p_backend_url: String, p_character_id: String) -> void:
	zone_world = p_world
	backend_url = p_backend_url
	character_id = p_character_id

	zone_world.local_stats_updated.connect(_on_stats_updated)
	zone_world.chat_received.connect(_on_chat_received)
	zone_world.inventory_refresh_requested.connect(refresh_backend_data)
	_root_ui.visible = true
	refresh_backend_data()

func _build_hud() -> void:
	_root_ui = Control.new()
	_root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_ui.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_ui.visible = false
	add_child(_root_ui)

	# 1. 左上：ステータス＆クイック転職バー
	var top_left := PanelContainer.new()
	top_left.position = Vector2(14, 14)
	top_left.custom_minimum_size = Vector2(395, 112)
	_root_ui.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	top_left.add_child(tl_vbox)

	_stats_label = Label.new()
	_stats_label.text = "Lv.1 剣士 | SP:2 | 💰 500G | EXP: 0/100"
	tl_vbox.add_child(_stats_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 165
	_hp_bar.value = 165
	_hp_bar.custom_minimum_size = Vector2(365, 22)
	tl_vbox.add_child(_hp_bar)

	var quick_hbox := HBoxContainer.new()
	tl_vbox.add_child(quick_hbox)
	for jkey in ["warrior", "mage", "samurai", "magitech", "angler"]:
		var btn := Button.new()
		btn.text = str(GameData.JOBS[jkey]["name"]).split(" ")[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void:
			if zone_world != null:
				zone_world.request_change_job(jkey)
		)
		quick_hbox.add_child(btn)

	var all_jobs_btn := Button.new()
	all_jobs_btn.text = "全16職..."
	all_jobs_btn.focus_mode = Control.FOCUS_NONE
	all_jobs_btn.pressed.connect(_toggle_growth_panel)
	quick_hbox.add_child(all_jobs_btn)

	# 2. 右上：スキルツリー/ジョブ・バッグ/取引所・スマホUI切替
	var top_right := HBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.position = Vector2(-620, 14)
	top_right.add_theme_constant_override("separation", 6)
	_root_ui.add_child(top_right)

	var growth_btn := Button.new()
	growth_btn.text = "🌳 16職・スキル・生活 (K)"
	growth_btn.custom_minimum_size = Vector2(210, 42)
	growth_btn.modulate = Color(0.75, 1.0, 0.78)
	growth_btn.focus_mode = Control.FOCUS_NONE
	growth_btn.pressed.connect(_toggle_growth_panel)
	top_right.add_child(growth_btn)

	var bag_btn := Button.new()
	bag_btn.text = "🎒 装備・クラフト・取引所 (B)"
	bag_btn.custom_minimum_size = Vector2(230, 42)
	bag_btn.focus_mode = Control.FOCUS_NONE
	bag_btn.pressed.connect(_toggle_bag_panel)
	top_right.add_child(bag_btn)

	var touch_toggle := Button.new()
	touch_toggle.text = "📱 スマホUI"
	touch_toggle.custom_minimum_size = Vector2(120, 42)
	touch_toggle.focus_mode = Control.FOCUS_NONE
	touch_toggle.pressed.connect(func() -> void:
		_mobile_ui_enabled = not _mobile_ui_enabled
		_touch_layer.visible = _mobile_ui_enabled
	)
	top_right.add_child(touch_toggle)

	# 3. 左下：マルチプレイチャット欄
	var chat_panel := PanelContainer.new()
	chat_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat_panel.position = Vector2(14, -225)
	chat_panel.custom_minimum_size = Vector2(390, 210)
	_root_ui.add_child(chat_panel)

	var chat_vbox := VBoxContainer.new()
	chat_panel.add_child(chat_vbox)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.append_text("[color=#99e6ff]✨ 星降る大樹の都ソラリスへようこそ！\n💡 WASD:移動 / Space:ジャンプ / C・Ctrl:しゃがみ(隠密) / 左クリック・J:攻撃 / 1:技 / 2:回復 / 3:奥義 / E:採集 / K:16職&スキル[/color]\n")
	chat_vbox.add_child(_chat_log)

	var chat_hbox := HBoxContainer.new()
	chat_vbox.add_child(chat_hbox)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Enterでチャット発言（頭上に吹き出し表示！）"
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(_on_chat_submitted)
	chat_hbox.add_child(_chat_input)

	var send_btn := Button.new()
	send_btn.text = "送信"
	send_btn.focus_mode = Control.FOCUS_NONE
	send_btn.pressed.connect(func() -> void: _on_chat_submitted(_chat_input.text))
	chat_hbox.add_child(send_btn)

	# 4. 右下：アクション＆ジャンプ/しゃがみバー（PC・スマホ両対応）
	var action_col := VBoxContainer.new()
	action_col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_col.position = Vector2(-590, -142)
	action_col.add_theme_constant_override("separation", 6)
	_root_ui.add_child(action_col)

	var posture_box := HBoxContainer.new()
	posture_box.alignment = BoxContainer.ALIGNMENT_END
	posture_box.add_theme_constant_override("separation", 6)
	action_col.add_child(posture_box)

	var jump_btn := Button.new()
	jump_btn.text = "⬆ ジャンプ [Space]"
	jump_btn.custom_minimum_size = Vector2(150, 44)
	jump_btn.modulate = Color(0.75, 0.92, 1.0)
	jump_btn.focus_mode = Control.FOCUS_NONE
	jump_btn.pressed.connect(func() -> void:
		if zone_world:
			_crouch_toggled = false
			_update_crouch_btn_visual()
			zone_world.request_jump()
	)
	posture_box.add_child(jump_btn)

	_crouch_btn = Button.new()
	_crouch_btn.text = "⬇ しゃがみ [C/Ctrl]"
	_crouch_btn.custom_minimum_size = Vector2(160, 44)
	_crouch_btn.modulate = Color(0.85, 0.85, 0.95)
	_crouch_btn.focus_mode = Control.FOCUS_NONE
	_crouch_btn.pressed.connect(func() -> void:
		_crouch_toggled = not _crouch_toggled
		_update_crouch_btn_visual()
	)
	posture_box.add_child(_crouch_btn)

	var action_box := HBoxContainer.new()
	action_box.add_theme_constant_override("separation", 6)
	action_col.add_child(action_box)

	_add_action_btn(action_box, "⚔ 攻撃\n[左クリック/J]", Color(0.95, 0.85, 0.55), func() -> void:
		if zone_world: zone_world.request_basic_attack()
	)
	_skill1_btn = _add_action_btn(action_box, "💥 旋風斬り\n[1]", Color(1.0, 0.58, 0.45), func() -> void:
		if zone_world: zone_world.request_skill_1()
	)
	_add_action_btn(action_box, "💚 範囲回復\n[2]", Color(0.45, 0.95, 0.58), func() -> void:
		if zone_world: zone_world.request_heal_skill()
	)
	_ult_btn = _add_action_btn(action_box, "🔒 奥義\n[3] Kで解放", Color(0.95, 0.65, 1.0), func() -> void:
		if zone_world: zone_world.request_ultimate_skill()
	)
	_add_action_btn(action_box, "🌲🎣 採集/釣\n[E]", Color(0.45, 0.85, 1.0), func() -> void:
		if zone_world: zone_world.request_gather_or_fish()
	)

	_build_mobile_touch_layer()
	_build_bag_craft_market_panel()
	_build_growth_panel()

func _add_action_btn(parent: Control, label: String, col: Color, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(110, 66)
	btn.modulate = col
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn

func _build_mobile_touch_layer() -> void:
	_touch_layer = Control.new()
	_touch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	_touch_layer.visible = _mobile_ui_enabled
	_root_ui.add_child(_touch_layer)

	_stick_base = Panel.new()
	_stick_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stick_base.position = Vector2(420, -175)
	_stick_base.custom_minimum_size = Vector2(140, 140)
	_stick_base.size = Vector2(140, 140)
	_stick_base.gui_input.connect(_on_stick_gui_input)
	_touch_layer.add_child(_stick_base)

	var hint := Label.new()
	hint.text = "仮想スティック"
	hint.position = Vector2(22, -24)
	_stick_base.add_child(hint)

	_stick_knob = Panel.new()
	_stick_knob.size = Vector2(52, 52)
	_stick_knob.position = Vector2(44, 44)
	_stick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick_base.add_child(_stick_knob)

func _on_stick_gui_input(event: InputEvent) -> void:
	var center := Vector2(70, 70)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_stick_dragging = mb.pressed
			if not _stick_dragging:
				_stick_vector = Vector2.ZERO
				_stick_knob.position = center - Vector2(26, 26)
			else:
				_update_stick_pos(mb.position)
	elif event is InputEventMouseMotion and _stick_dragging:
		_update_stick_pos((event as InputEventMouseMotion).position)

func _update_stick_pos(local_pos: Vector2) -> void:
	var center := Vector2(70, 70)
	var diff := local_pos - center
	var max_r: float = 52.0
	if diff.length() > max_r:
		diff = diff.normalized() * max_r
	_stick_knob.position = center + diff - Vector2(26, 26)
	_stick_vector = diff / max_r

## ================== 新設：全16職業・SPスキルツリー・5大生活熟練度モーダル ==================

func _build_growth_panel() -> void:
	_growth_panel = PanelContainer.new()
	_growth_panel.set_anchors_preset(Control.PRESET_CENTER)
	_growth_panel.position = Vector2(-430, -260)
	_growth_panel.custom_minimum_size = Vector2(860, 520)
	_growth_panel.visible = false
	_root_ui.add_child(_growth_panel)

	var main_v := VBoxContainer.new()
	_growth_panel.add_child(main_v)

	var header := HBoxContainer.new()
	main_v.add_child(header)

	_sp_header_lbl = Label.new()
	_sp_header_lbl.text = "🌳 エテルニア成長画面（全16職業・SPスキルツリー・生活熟練度） | 残りSP: 2"
	_sp_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sp_header_lbl.modulate = Color(1.0, 0.94, 0.62)
	header.add_child(_sp_header_lbl)

	var close_btn := Button.new()
	close_btn.text = "✖ 閉じる"
	close_btn.pressed.connect(func() -> void: _growth_panel.visible = false)
	header.add_child(close_btn)

	_growth_status_lbl = Label.new()
	_growth_status_lbl.text = "ジョブクリスタルで全16職にいつでも自由転職！SPで奥義 [3キー] を解放しましょう！"
	_growth_status_lbl.modulate = Color(0.82, 0.96, 1.0)
	main_v.add_child(_growth_status_lbl)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(tabs)

	# --- タブ1：SPスキルツリー ---
	var tree_tab := VBoxContainer.new()
	tree_tab.name = "🌳 SPスキルツリー"
	tabs.add_child(tree_tab)

	var tree_top := HBoxContainer.new()
	tree_tab.add_child(tree_top)
	var tree_desc := Label.new()
	tree_desc.text = "レベルアップで獲得したSPを振ってビルド強化！（まずTier 1に1振り → 中央の『🌟 奥義解放』が取れます！）"
	tree_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_top.add_child(tree_desc)

	var reset_btn := Button.new()
	reset_btn.text = "🔄 無料SPリセット"
	reset_btn.modulate = Color(1.0, 0.78, 0.65)
	reset_btn.pressed.connect(_on_reset_skills_pressed)
	tree_top.add_child(reset_btn)

	_skill_tree_box = VBoxContainer.new()
	_skill_tree_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skill_tree_box.add_theme_constant_override("separation", 12)
	tree_tab.add_child(_skill_tree_box)

	# --- タブ2：全16職業・自由ジョブチェンジ ---
	var jobs_scroll := ScrollContainer.new()
	jobs_scroll.name = "✨ 全16職業・自由転職"
	tabs.add_child(jobs_scroll)

	var jobs_v := VBoxContainer.new()
	jobs_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jobs_v.add_theme_constant_override("separation", 10)
	jobs_scroll.add_child(jobs_v)

	for cat in GameData.JOB_CATEGORIES:
		var cat_lbl := Label.new()
		cat_lbl.text = "━━ " + str(cat["name"]) + " ━━"
		cat_lbl.modulate = Color(1.0, 0.90, 0.55)
		jobs_v.add_child(cat_lbl)

		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		jobs_v.add_child(grid)

		for jkey in GameData.JOBS.keys():
			var jd: Dictionary = GameData.JOBS[jkey]
			if str(jd["category"]) != str(cat["id"]):
				continue
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(card)

			var h := HBoxContainer.new()
			card.add_child(h)

			var info := Label.new()
			info.text = "%s\n%s | 技1:%s / 奥義:%s" % [
				str(jd["name"]),
				str(jd["role"]),
				str(jd["skill1_name"]),
				str(jd["ult_name"])
			]
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(info)

			var jbtn := Button.new()
			jbtn.text = "転職する"
			jbtn.modulate = jd["color"].lightened(0.35)
			var target_job: String = str(jkey)
			jbtn.pressed.connect(func() -> void:
				if zone_world != null:
					zone_world.request_change_job(target_job)
					_growth_status_lbl.text = "✨ 『%s』に転職しました！3D衣装と固有武器が変更されました！" % str(jd["name"])
			)
			h.add_child(jbtn)

	# --- タブ3：5大生活熟練度 ---
	var life_tab := VBoxContainer.new()
	life_tab.name = "🌱 5大生活熟練度"
	life_tab.add_theme_constant_override("separation", 10)
	tabs.add_child(life_tab)

	var life_hint := Label.new()
	life_hint.text = "伐採・採掘・釣り・クラフト・農業を行うたびに熟練度が成長し、豊作（素材2倍）確率がアップします！"
	life_tab.add_child(life_hint)

	_life_skill_box = VBoxContainer.new()
	_life_skill_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_life_skill_box.add_theme_constant_override("separation", 10)
	life_tab.add_child(_life_skill_box)

func _toggle_growth_panel() -> void:
	_growth_panel.visible = not _growth_panel.visible
	if _growth_panel.visible:
		_bag_panel.visible = false
		refresh_backend_data()
		_rebuild_skill_tree_ui()
		_rebuild_life_skills_ui()

func _rebuild_skill_tree_ui() -> void:
	for c in _skill_tree_box.get_children():
		c.queue_free()

	_sp_header_lbl.text = "🌳 エテルニア成長画面（全16職業・SPスキルツリー・生活熟練度） | 残りSP: %d" % _current_sp

	# Tier 1（左・右）、Tier 2（中央奥義）、Tier 3（左・右）の3段ツリーレイアウト
	for tier in [1, 2, 3]:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 24)
		_skill_tree_box.add_child(row)

		for ndef in GameData.SKILL_TREE_NODES:
			if int(ndef["tier"]) != tier:
				continue
			var nid: String = str(ndef["id"])
			var cur_r: int = int(_learned_skills.get(nid, 0))
			var max_r: int = int(ndef["max_rank"])

			var card := PanelContainer.new()
			card.custom_minimum_size = Vector2(360 if tier != 2 else 520, 96)
			row.add_child(card)

			var v := VBoxContainer.new()
			card.add_child(v)

			var title_l := Label.new()
			title_l.text = "%s  [Rank %d / %d]" % [str(ndef["title"]), cur_r, max_r]
			title_l.modulate = Color(0.55, 1.0, 0.65) if cur_r >= max_r else (Color(1.0, 0.92, 0.50) if cur_r > 0 else Color(0.95, 0.95, 0.98))
			v.add_child(title_l)

			var desc_l := Label.new()
			desc_l.text = "%s (%s)" % [str(ndef["desc"]), str(ndef["req_text"])]
			desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(desc_l)

			var abtn := Button.new()
			abtn.text = "✨ MAX習得済み" if cur_r >= max_r else "＋ 1 SP振って習得・強化"
			abtn.disabled = (cur_r >= max_r or _current_sp <= 0)
			abtn.pressed.connect(func() -> void: _on_allocate_skill_pressed(nid))
			v.add_child(abtn)

func _rebuild_life_skills_ui() -> void:
	for c in _life_skill_box.get_children():
		c.queue_free()

	for cat_key in ["woodcutting", "mining", "fishing", "crafting", "farming"]:
		var meta: Dictionary = GameData.LIFE_SKILL_META[cat_key]
		var ldata: Dictionary = _life_skills.get(cat_key, {"level": 1, "exp": 0, "next_exp": 60})
		var lv: int = int(ldata.get("level", 1))
		var exp_v: int = int(ldata.get("exp", 0))
		var next_v: int = maxi(1, int(ldata.get("next_exp", lv * 60)))

		var panel := PanelContainer.new()
		_life_skill_box.add_child(panel)

		var v := VBoxContainer.new()
		panel.add_child(v)

		var lbl := Label.new()
		lbl.text = "%s  —  熟練 Lv.%d  (EXP %d / %d)  |  %s" % [str(meta["name"]), lv, exp_v, next_v, str(meta["bonus"])]
		v.add_child(lbl)

		var bar := ProgressBar.new()
		bar.max_value = next_v
		bar.value = exp_v
		bar.custom_minimum_size = Vector2(0, 18)
		v.add_child(bar)

func _on_allocate_skill_pressed(node_id: String) -> void:
	if character_id.is_empty():
		# オフライン時はローカル仮振り分け
		_learned_skills[node_id] = int(_learned_skills.get(node_id, 0)) + 1
		_current_sp = maxi(0, _current_sp - 1)
		if zone_world != null:
			zone_world.request_sync_skills(_learned_skills, _current_sp)
		_rebuild_skill_tree_ui()
		return

	_http_json("/api/skills/allocate", HTTPClient.METHOD_POST, {
		"character_id": character_id,
		"node_id": node_id
	}, func(res: Dictionary) -> void:
		if bool(res.get("ok", false)):
			_apply_backend_character_snapshot(res)
			if zone_world != null:
				zone_world.request_sync_skills(_learned_skills, _current_sp)
			_growth_status_lbl.text = "🎉 スキルを習得しました！ステータス＆奥義が即座に反映されました！"
		else:
			_growth_status_lbl.text = "⚠ 習得できません: " + str(res.get("error", ""))
	)

func _on_reset_skills_pressed() -> void:
	if character_id.is_empty():
		_learned_skills.clear()
		_current_sp = 2
		if zone_world != null:
			zone_world.request_sync_skills(_learned_skills, _current_sp)
		_rebuild_skill_tree_ui()
		return

	_http_json("/api/skills/reset", HTTPClient.METHOD_POST, {
		"character_id": character_id
	}, func(res: Dictionary) -> void:
		if bool(res.get("ok", false)):
			_apply_backend_character_snapshot(res)
			if zone_world != null:
				zone_world.request_sync_skills(_learned_skills, _current_sp)
			_growth_status_lbl.text = "🔄 スキルポイントを全額リセットしました！好きなビルドに振り直せます！"
	)

## ================== インベントリ・クラフト・マーケット画面 ==================

func _build_bag_craft_market_panel() -> void:
	_bag_panel = PanelContainer.new()
	_bag_panel.set_anchors_preset(Control.PRESET_CENTER)
	_bag_panel.position = Vector2(-420, -240)
	_bag_panel.custom_minimum_size = Vector2(840, 480)
	_bag_panel.visible = false
	_root_ui.add_child(_bag_panel)

	var main_v := VBoxContainer.new()
	_bag_panel.add_child(main_v)

	var header := HBoxContainer.new()
	main_v.add_child(header)

	var title := Label.new()
	title.text = "🎒 インベントリ（3D着せ替え） / 🔨 クラフト / ⚖ プレイヤー取引所 (SQLite連動)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var refresh_btn := Button.new()
	refresh_btn.text = "🔄 更新"
	refresh_btn.pressed.connect(refresh_backend_data)
	header.add_child(refresh_btn)

	var close_btn := Button.new()
	close_btn.text = "✖ 閉じる"
	close_btn.pressed.connect(func() -> void: _bag_panel.visible = false)
	header.add_child(close_btn)

	_bag_status_lbl = Label.new()
	_bag_status_lbl.text = "素材を集めて『紅蓮の大剣』や『桜花の名刀』をクラフトし、マーケットで売買できます！"
	_bag_status_lbl.modulate = Color(0.85, 0.95, 1.0)
	main_v.add_child(_bag_status_lbl)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	main_v.add_child(cols)

	_inv_list_box = _create_scroll_column(cols, "📦 所持アイテム（装備/出品）")
	_craft_list_box = _create_scroll_column(cols, "🔨 クラフト製作（熟練度UP!）")
	_market_list_box = _create_scroll_column(cols, "⚖ マーケット出品一覧")

func _create_scroll_column(parent: Control, heading: String) -> VBoxContainer:
	var col_v := VBoxContainer.new()
	col_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(col_v)

	var lbl := Label.new()
	lbl.text = heading
	lbl.modulate = Color(1.0, 0.92, 0.55)
	col_v.add_child(lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_v.add_child(scroll)

	var list_v := VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_v)
	return list_v

func _toggle_bag_panel() -> void:
	_bag_panel.visible = not _bag_panel.visible
	if _bag_panel.visible:
		_growth_panel.visible = false
		refresh_backend_data()

func refresh_backend_data() -> void:
	if character_id.is_empty():
		_bag_status_lbl.text = "※オフラインモード（Backend未接続）のためDB取引は休止中です。"
		return
	_http_json("/api/character/" + character_id, HTTPClient.METHOD_GET, {}, _apply_backend_character_snapshot)
	_http_json("/api/market", HTTPClient.METHOD_GET, {}, _populate_market)

func _apply_backend_character_snapshot(data: Dictionary) -> void:
	if data.has("character") and data["character"] is Dictionary:
		var c: Dictionary = data["character"]
		_current_sp = int(c.get("skill_points", _current_sp))
		if c.get("learned_skills", {}) is Dictionary:
			_learned_skills = c["learned_skills"]
	if data.has("life_skills") and data["life_skills"] is Dictionary:
		_life_skills = data["life_skills"]
	_populate_character_and_craft(data)
	_rebuild_skill_tree_ui()
	_rebuild_life_skills_ui()
	_refresh_skill_button_labels()

func _populate_character_and_craft(data: Dictionary) -> void:
	for c in _inv_list_box.get_children():
		c.queue_free()
	for c in _craft_list_box.get_children():
		c.queue_free()

	var inv: Array = data.get("inventory", [])
	for item in inv:
		var row := HBoxContainer.new()
		_inv_list_box.add_child(row)
		var eq_mark: String = "【装備中】" if int(item.get("is_equipped", 0)) == 1 else ""
		var lbl := Label.new()
		lbl.text = "%s%s x%d" % [eq_mark, str(item.get("name", "")), int(item.get("quantity", 1))]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var slot: String = str(item.get("equip_slot", ""))
		var inv_id: String = str(item.get("id", ""))
		var item_id: String = str(item.get("item_id", ""))
		if not slot.is_empty() and int(item.get("is_equipped", 0)) == 0:
			var eq_btn := Button.new()
			eq_btn.text = "装備"
			eq_btn.pressed.connect(func() -> void:
				_http_json("/api/inventory/equip", HTTPClient.METHOD_POST, {"character_id": character_id, "inventory_id": inv_id}, func(res: Dictionary) -> void:
					if zone_world != null and res.has("equipped_item_id"):
						zone_world.request_update_weapon(str(res["equipped_item_id"]))
					_bag_status_lbl.text = "✨ 装備を変更し、3Dキャラクターの見た目に反映しました！"
					refresh_backend_data()
				)
			)
			row.add_child(eq_btn)

		if int(item.get("is_equipped", 0)) == 0:
			var sell_btn := Button.new()
			sell_btn.text = "出品(80G)"
			sell_btn.pressed.connect(func() -> void:
				_http_json("/api/market/list", HTTPClient.METHOD_POST, {
					"character_id": character_id,
					"item_id": item_id,
					"quantity": 1,
					"price_per_unit": 80
				}, func(_res: Dictionary) -> void:
					_bag_status_lbl.text = "⚖ マーケットに 80G で出品しました！"
					refresh_backend_data()
				)
			)
			row.add_child(sell_btn)

	var recipes: Array = [
		{"id": "craft_flame_blade", "title": "🔥 紅蓮の大剣 (攻+34)", "need": "原木x2 + 銅鉱石x3"},
		{"id": "craft_sakura_katana", "title": "🌸 桜花の名刀 (攻+24)", "need": "銅鉱石x2 + スライムゼリーx1"},
		{"id": "craft_grilled_fish", "title": "🐟 虹色マスの塩焼き", "need": "虹色マスx1 + 原木x1"},
		{"id": "craft_mushroom_stew", "title": "🍲 濃厚キノコシチュー", "need": "森の赤キノコx2"},
		{"id": "craft_heal_potion", "title": "🧪 回復ポーションx2", "need": "スライムゼリーx2"},
		{"id": "craft_wooden_table", "title": "🪑 カントリーテーブル", "need": "原木x4"}
	]
	for r in recipes:
		var box := VBoxContainer.new()
		_craft_list_box.add_child(box)
		var r_lbl := Label.new()
		r_lbl.text = "%s\n  必要: %s" % [str(r["title"]), str(r["need"])]
		box.add_child(r_lbl)
		var c_btn := Button.new()
		c_btn.text = "クラフトする"
		var rid: String = str(r["id"])
		c_btn.pressed.connect(func() -> void:
			_http_json("/api/craft", HTTPClient.METHOD_POST, {"character_id": character_id, "recipe_id": rid}, func(res: Dictionary) -> void:
				if bool(res.get("ok", false)):
					_bag_status_lbl.text = "🔨 クラフト大成功！クラフト熟練度EXP +25 獲得！"
					_apply_backend_character_snapshot(res)
				else:
					_bag_status_lbl.text = "⚠ クラフト失敗: " + str(res.get("error", "素材不足"))
			)
		)
		box.add_child(c_btn)

func _populate_market(data: Dictionary) -> void:
	for c in _market_list_box.get_children():
		c.queue_free()
	var listings: Array = data.get("listings", [])
	if listings.is_empty():
		var empty_l := Label.new()
		empty_l.text = "現在出品されているアイテムはありません。\n左の所持品から『出品』してみましょう！"
		_market_list_box.add_child(empty_l)
		return

	for entry in listings:
		var row := HBoxContainer.new()
		_market_list_box.add_child(row)
		var total_p: int = int(entry.get("quantity", 1)) * int(entry.get("price_per_unit", 50))
		var lbl := Label.new()
		lbl.text = "%s x%d (%dG)\n出品:%s" % [str(entry.get("item_name", "")), int(entry.get("quantity", 1)), total_p, str(entry.get("seller_name", ""))]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var lid: String = str(entry.get("id", ""))
		var buy_btn := Button.new()
		buy_btn.text = "購入"
		buy_btn.pressed.connect(func() -> void:
			_http_json("/api/market/buy", HTTPClient.METHOD_POST, {"buyer_id": character_id, "listing_id": lid}, func(res: Dictionary) -> void:
				if bool(res.get("ok", false)):
					_bag_status_lbl.text = "💰 マーケットで購入完了！"
					if zone_world != null:
						zone_world.request_sync_gold()
					refresh_backend_data()
				else:
					_bag_status_lbl.text = "⚠ 購入失敗: " + str(res.get("error", ""))
			)
		)
		row.add_child(buy_btn)

func _http_json(api_path: String, method: HTTPClient.Method, payload: Dictionary, cb: Callable) -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_res: int, _code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary and cb.is_valid():
			cb.call(parsed)
		http.queue_free()
	)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body_str: String = "" if method == HTTPClient.METHOD_GET else JSON.stringify(payload)
	http.request(backend_url + api_path, headers, method, body_str)

func _refresh_skill_button_labels() -> void:
	var jd: Dictionary = GameData.JOBS.get(_current_job, GameData.JOBS["warrior"])
	if _skill1_btn != null:
		_skill1_btn.text = "💥 %s\n[1]" % str(jd["skill1_name"])
	if _ult_btn != null:
		var unlocked: bool = int(_learned_skills.get("ult_unlock", 0)) >= 1
		if unlocked:
			_ult_btn.text = "🌟 %s\n[3]" % str(jd["ult_name"]).left(8)
			_ult_btn.modulate = jd["ult_color"].lightened(0.25)
		else:
			_ult_btn.text = "🔒 奥義\n[3] Kで解放"
			_ult_btn.modulate = Color(0.70, 0.65, 0.78)

func _on_stats_updated(s: Dictionary) -> void:
	_current_job = str(s.get("job", _current_job))
	_current_sp = int(s.get("skill_points", _current_sp))
	if s.get("learned_skills", {}) is Dictionary:
		_learned_skills = s["learned_skills"]

	var jname: String = str(GameData.JOBS.get(_current_job, GameData.JOBS["warrior"])["name"]).split(" ")[0]
	_stats_label.text = "%s | Lv.%d %s | SP:%d | 💰 %dG | EXP %d/%d" % [
		str(s.get("name", "")),
		int(s.get("level", 1)),
		jname,
		_current_sp,
		int(s.get("gold", 0)),
		int(s.get("exp", 0)),
		int(s.get("next_exp", 100))
	]
	_hp_bar.max_value = maxi(1, int(s.get("max_hp", 100)))
	_hp_bar.value = int(s.get("hp", 100))
	_refresh_skill_button_labels()
	if _growth_panel.visible:
		_rebuild_skill_tree_ui()

func _on_chat_received(sender_name: String, message: String, is_system: bool) -> void:
	if is_system:
		_chat_log.append_text("[color=#ffe066]★ %s[/color]\n" % message)
	else:
		_chat_log.append_text("[b][color=#80ffaa]%s:[/color][/b] %s\n" % [sender_name, message])

func _on_chat_submitted(text: String) -> void:
	if zone_world != null and not text.strip_edges().is_empty():
		zone_world.send_chat(text)
	_chat_input.clear()
	_chat_input.release_focus()

func _process(_delta: float) -> void:
	if zone_world == null or not zone_world.is_active:
		return

	var typing_chat: bool = (get_viewport().gui_get_focus_owner() is LineEdit)
	var move := Vector2.ZERO
	var hold_crouch: bool = false
	if not typing_chat:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			move.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			move.y += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			move.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			move.x += 1.0
		hold_crouch = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_SHIFT)

	if _stick_vector.length() > 0.05:
		move += _stick_vector

	zone_world.set_move_input(move)
	zone_world.set_crouch_input(hold_crouch or _crouch_toggled)

func _update_crouch_btn_visual() -> void:
	if _crouch_btn == null:
		return
	if _crouch_toggled:
		_crouch_btn.text = "🥷 しゃがみ中 [C]"
		_crouch_btn.modulate = Color(0.55, 1.0, 0.72)
	else:
		_crouch_btn.text = "⬇ しゃがみ [C/Ctrl]"
		_crouch_btn.modulate = Color(0.85, 0.85, 0.95)

func _unhandled_input(event: InputEvent) -> void:
	if zone_world == null or not zone_world.is_active:
		return
	if _bag_panel.visible or _growth_panel.visible:
		return
	# 画面の何もない場所を左クリックで通常攻撃！
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			zone_world.request_basic_attack()

func _unhandled_key_input(event: InputEvent) -> void:
	if zone_world == null or not zone_world.is_active:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		match ke.physical_keycode:
			KEY_SPACE:
				_crouch_toggled = false
				_update_crouch_btn_visual()
				zone_world.request_jump()
			KEY_C:
				_crouch_toggled = not _crouch_toggled
				_update_crouch_btn_visual()
			KEY_J:
				zone_world.request_basic_attack()
			KEY_1:
				zone_world.request_skill_1()
			KEY_2:
				zone_world.request_heal_skill()
			KEY_3:
				zone_world.request_ultimate_skill()
			KEY_E, KEY_F:
				zone_world.request_gather_or_fish()
			KEY_K:
				_toggle_growth_panel()
			KEY_B, KEY_I:
				_toggle_bag_panel()
			KEY_ENTER, KEY_KP_ENTER:
				_chat_input.grab_focus()
