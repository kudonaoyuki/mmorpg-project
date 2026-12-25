class_name HudController
extends CanvasLayer
## エテルニア・ライフ・オンライン — PC＆スマホ両対応クロスプラットフォームHUD
## ステータス・頭上チャット・16職業自由転職・SPスキルツリー・5大生活熟練度・インベントリ/クラフト/取引所を統合！

var zone_world: ZoneWorld = null
var backend_url: String = GameData.DEFAULT_BACKEND_URL
var character_id: String = ""

var _root_ui: Control
var _stats_label: Label
var _job_label: Label
var _wallet_label: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _exp_bar: ProgressBar
var _exp_text: Label
var _backdrop: ColorRect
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
	_root_ui.theme = UiTheme.hud()
	add_child(_root_ui)

	# 1. 左上：ステータス＆クイック転職バー
	var top_left := PanelContainer.new()
	top_left.position = Vector2(14, 14)
	top_left.custom_minimum_size = Vector2(380, 0)
	_root_ui.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	top_left.add_child(tl_vbox)

	tl_vbox.add_theme_constant_override("separation", 5)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	tl_vbox.add_child(name_row)
	_stats_label = Label.new()
	_stats_label.clip_text = true
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.ink(_stats_label, UiTheme.CREAM, 19)
	name_row.add_child(_stats_label)
	_job_label = Label.new()
	UiTheme.ink(_job_label, UiTheme.GOLD_TEXT, 16)
	name_row.add_child(_job_label)

	_hp_bar = ProgressBar.new()
	_hp_text = _add_bar_text(_hp_bar, 22)
	UiTheme.color_bar(_hp_bar, Color("56a845"))
	tl_vbox.add_child(_hp_bar)
	_exp_bar = ProgressBar.new()
	_exp_text = _add_bar_text(_exp_bar, 17)
	UiTheme.color_bar(_exp_bar, Color("d79a35"))
	tl_vbox.add_child(_exp_bar)

	_wallet_label = Label.new()
	tl_vbox.add_child(_wallet_label)

	var quick_hbox := HBoxContainer.new()
	tl_vbox.add_child(quick_hbox)
	for jkey in ["warrior", "mage", "samurai", "magitech", "angler"]:
		var btn := Button.new()
		btn.text = str(GameData.JOBS[jkey]["name"]).split(" ")[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			if zone_world != null:
				zone_world.request_change_job(jkey)
		)
		quick_hbox.add_child(btn)

	var all_jobs_btn := Button.new()
	all_jobs_btn.text = "全職業…"
	all_jobs_btn.focus_mode = Control.FOCUS_NONE
	all_jobs_btn.add_theme_font_size_override("font_size", 13)
	all_jobs_btn.pressed.connect(_toggle_growth_panel)
	quick_hbox.add_child(all_jobs_btn)

	# 2. 右上：スキルツリー/ジョブ・バッグ/取引所・スマホUI切替
	var top_right := HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 8)
	_root_ui.add_child(top_right)
	_pin(top_right, Control.PRESET_TOP_RIGHT, Vector2(-14, 14))

	var growth_btn := Button.new()
	growth_btn.text = "🌳 職業・スキル [K]"
	growth_btn.custom_minimum_size = Vector2(0, 42)
	growth_btn.focus_mode = Control.FOCUS_NONE
	growth_btn.pressed.connect(_toggle_growth_panel)
	top_right.add_child(growth_btn)

	var bag_btn := Button.new()
	bag_btn.text = "🎒 持ち物・クラフト・取引所 [B]"
	bag_btn.custom_minimum_size = Vector2(0, 42)
	bag_btn.focus_mode = Control.FOCUS_NONE
	bag_btn.pressed.connect(_toggle_bag_panel)
	top_right.add_child(bag_btn)

	var touch_toggle := Button.new()
	touch_toggle.text = "📱 スマホUI"
	touch_toggle.custom_minimum_size = Vector2(0, 42)
	touch_toggle.focus_mode = Control.FOCUS_NONE
	touch_toggle.pressed.connect(func() -> void:
		_mobile_ui_enabled = not _mobile_ui_enabled
		_touch_layer.visible = _mobile_ui_enabled
	)
	top_right.add_child(touch_toggle)

	# 3. 左下：マルチプレイチャット欄
	var chat_panel := PanelContainer.new()
	chat_panel.custom_minimum_size = Vector2(390, 200)
	_root_ui.add_child(chat_panel)
	_pin(chat_panel, Control.PRESET_BOTTOM_LEFT, Vector2(14, -14))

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
	_chat_input.placeholder_text = "Enterでチャット"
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
	action_col.add_theme_constant_override("separation", 7)
	_root_ui.add_child(action_col)
	_pin(action_col, Control.PRESET_BOTTOM_RIGHT, Vector2(-14, -14))

	var posture_box := HBoxContainer.new()
	posture_box.alignment = BoxContainer.ALIGNMENT_END
	posture_box.add_theme_constant_override("separation", 6)
	action_col.add_child(posture_box)

	var jump_btn := Button.new()
	jump_btn.text = "⬆ ジャンプ [Space]"
	jump_btn.custom_minimum_size = Vector2(150, 38)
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
	_crouch_btn.custom_minimum_size = Vector2(170, 38)
	_crouch_btn.focus_mode = Control.FOCUS_NONE
	_crouch_btn.pressed.connect(func() -> void:
		_crouch_toggled = not _crouch_toggled
		_update_crouch_btn_visual()
	)
	posture_box.add_child(_crouch_btn)

	var action_box := HBoxContainer.new()
	action_box.add_theme_constant_override("separation", 6)
	action_col.add_child(action_box)

	_add_action_btn(action_box, "⚔ 攻撃\n[左クリック/J]", Color("b8862f"), func() -> void:
		if zone_world: zone_world.request_basic_attack()
	)
	_skill1_btn = _add_action_btn(action_box, "💥 旋風斬り\n[1]", Color("b8452f"), func() -> void:
		if zone_world: zone_world.request_skill_1()
	)
	_add_action_btn(action_box, "💚 範囲回復\n[2]", Color("4b8a3c"), func() -> void:
		if zone_world: zone_world.request_heal_skill()
	)
	_ult_btn = _add_action_btn(action_box, "🔒 奥義\n[3] Kで解放", LOCKED, func() -> void:
		if zone_world: zone_world.request_ultimate_skill()
	)
	_add_action_btn(action_box, "🌲 採集・釣り\n[E]", Color("3a7f9c"), func() -> void:
		if zone_world: zone_world.request_gather_or_fish()
	)

	_build_mobile_touch_layer()

	# 画面を開いている間は、後ろを少し暗くして区別する
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.10, 0.06, 0.03, 0.45)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	_root_ui.add_child(_backdrop)

	_build_bag_craft_market_panel()
	_build_growth_panel()

const LOCKED := Color("6b6172")

## 画面の角や中央に固定する。中身の大きさや画面の縦横比が変わってもずれない
func _pin(c: Control, preset: Control.LayoutPreset, offset: Vector2 = Vector2.ZERO) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER else (Control.GROW_DIRECTION_BEGIN if c.anchor_left > 0.5 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER else (Control.GROW_DIRECTION_BEGIN if c.anchor_top > 0.5 else Control.GROW_DIRECTION_END)
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y

func _add_bar_text(bar: ProgressBar, height: float) -> Label:
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 13 if height > 20.0 else 11)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.04))
	l.add_theme_constant_override("outline_size", 5)
	bar.add_child(l)
	return l

func _add_action_btn(parent: Control, label: String, col: Color, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(110, 66)
	UiTheme.color_button(btn, col)
	btn.add_theme_font_size_override("font_size", 14)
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
	_stick_base.add_theme_stylebox_override("panel", UiTheme.disc(Color(UiTheme.WOOD_DARK, 0.7), 70))
	_stick_base.gui_input.connect(_on_stick_gui_input)
	_touch_layer.add_child(_stick_base)

	var hint := Label.new()
	hint.text = "仮想スティック"
	hint.position = Vector2(22, -24)
	_stick_base.add_child(hint)

	_stick_knob = Panel.new()
	_stick_knob.size = Vector2(52, 52)
	_stick_knob.add_theme_stylebox_override("panel", UiTheme.disc(UiTheme.GOLD, 26))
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
	_growth_panel.theme = UiTheme.window()
	_growth_panel.add_theme_stylebox_override("panel", UiTheme.window_frame())
	_growth_panel.custom_minimum_size = Vector2(900, 580)
	_growth_panel.visible = false
	_growth_panel.visibility_changed.connect(_update_backdrop)
	_root_ui.add_child(_growth_panel)
	_pin(_growth_panel, Control.PRESET_CENTER)

	var main_v := VBoxContainer.new()
	_growth_panel.add_child(main_v)

	var header := HBoxContainer.new()
	main_v.add_child(header)

	_sp_header_lbl = Label.new()
	_sp_header_lbl.text = "🌳 職業とスキル　　残りSP：2"
	_sp_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.ink(_sp_header_lbl, UiTheme.HEADING, 21)
	header.add_child(_sp_header_lbl)

	var close_btn := Button.new()
	close_btn.text = "✖ 閉じる"
	close_btn.pressed.connect(func() -> void: _growth_panel.visible = false)
	header.add_child(close_btn)

	_growth_status_lbl = Label.new()
	_growth_status_lbl.text = "職業はいつでも変えられます。SPを使うと奥義 [3] を解放できます。"
	UiTheme.ink(_growth_status_lbl, UiTheme.INK_SOFT)
	main_v.add_child(_growth_status_lbl)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(tabs)

	# --- タブ1：SPスキルツリー ---
	var tree_tab := VBoxContainer.new()
	tree_tab.name = "🌳 スキル"
	tabs.add_child(tree_tab)

	var tree_top := HBoxContainer.new()
	tree_tab.add_child(tree_top)
	var tree_desc := Label.new()
	tree_desc.text = "まず上の段に1ポイント使うと、中央の「🌟 奥義解放」を選べるようになります。"
	tree_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_top.add_child(tree_desc)

	var reset_btn := Button.new()
	reset_btn.text = "🔄 SPを振り直す（無料）"
	reset_btn.pressed.connect(_on_reset_skills_pressed)
	tree_top.add_child(reset_btn)

	_skill_tree_box = VBoxContainer.new()
	_skill_tree_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skill_tree_box.add_theme_constant_override("separation", 12)
	tree_tab.add_child(_skill_tree_box)

	# --- タブ2：全16職業・自由ジョブチェンジ ---
	var jobs_scroll := ScrollContainer.new()
	jobs_scroll.name = "✨ 職業（全16種）"
	tabs.add_child(jobs_scroll)

	var jobs_v := VBoxContainer.new()
	jobs_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jobs_v.add_theme_constant_override("separation", 10)
	jobs_scroll.add_child(jobs_v)

	for cat in GameData.JOB_CATEGORIES:
		var cat_lbl := Label.new()
		cat_lbl.text = "◆ " + str(cat["name"])
		UiTheme.ink(cat_lbl, UiTheme.HEADING, 17)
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

			var info_v := VBoxContainer.new()
			info_v.add_theme_constant_override("separation", 1)
			info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(info_v)
			var jname := Label.new()
			jname.text = str(jd["name"])
			UiTheme.ink(jname, (jd["color"] as Color).darkened(0.45).lerp(UiTheme.INK, 0.35), 16)
			info_v.add_child(jname)
			var info := Label.new()
			info.text = "%s\n技：%s　奥義：%s" % [str(jd["role"]), str(jd["skill1_name"]), str(jd["ult_name"])]
			info.add_theme_font_size_override("font_size", 12)
			info.add_theme_color_override("font_color", UiTheme.INK_SOFT)
			info.clip_text = true
			info_v.add_child(info)

			var jbtn := Button.new()
			jbtn.text = "転職する"
			jbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var target_job: String = str(jkey)
			jbtn.pressed.connect(func() -> void:
				if zone_world != null:
					zone_world.request_change_job(target_job)
					_growth_status_lbl.text = "✨ 「%s」に転職しました。" % str(jd["name"])
			)
			h.add_child(jbtn)

	# --- タブ3：5大生活熟練度 ---
	var life_tab := VBoxContainer.new()
	life_tab.name = "🌱 生活スキル"
	life_tab.add_theme_constant_override("separation", 10)
	tabs.add_child(life_tab)

	var life_hint := Label.new()
	life_hint.text = "くり返すほど熟練度が上がり、素材が2倍手に入る確率が上がります。"
	life_tab.add_child(life_hint)

	_life_skill_box = VBoxContainer.new()
	_life_skill_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_life_skill_box.add_theme_constant_override("separation", 10)
	life_tab.add_child(_life_skill_box)

func _update_backdrop() -> void:
	_backdrop.visible = _growth_panel.visible or (_bag_panel != null and _bag_panel.visible)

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

	_sp_header_lbl.text = "🌳 職業とスキル　　残りSP：%d" % _current_sp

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
			card.custom_minimum_size = Vector2(380 if tier != 2 else 540, 0)
			row.add_child(card)

			var v := VBoxContainer.new()
			card.add_child(v)

			var title_l := Label.new()
			title_l.text = "%s　%d / %d" % [str(ndef["title"]), cur_r, max_r]
			UiTheme.ink(title_l, UiTheme.GOOD if cur_r >= max_r else (UiTheme.HEADING if cur_r > 0 else UiTheme.INK), 16)
			v.add_child(title_l)

			var desc_l := Label.new()
			desc_l.text = "%s (%s)" % [str(ndef["desc"]), str(ndef["req_text"])]
			desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_l.add_theme_font_size_override("font_size", 13)
			desc_l.add_theme_color_override("font_color", UiTheme.INK_SOFT)
			v.add_child(desc_l)

			var abtn := Button.new()
			abtn.text = "✨ 習得済み" if cur_r >= max_r else "＋ SPを1使って習得"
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
		lbl.text = "%s　Lv.%d　（%d / %d）　%s" % [str(meta["name"]), lv, exp_v, next_v, str(meta["bonus"])]
		v.add_child(lbl)

		var bar := ProgressBar.new()
		bar.max_value = next_v
		bar.value = exp_v
		bar.custom_minimum_size = Vector2(0, 16)
		bar.show_percentage = false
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
			_growth_status_lbl.text = "🎉 スキルを習得しました。"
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
			_growth_status_lbl.text = "🔄 SPをすべて戻しました。好きなスキルに振り直せます。"
	)

## ================== インベントリ・クラフト・マーケット画面 ==================

func _build_bag_craft_market_panel() -> void:
	_bag_panel = PanelContainer.new()
	_bag_panel.theme = UiTheme.window()
	_bag_panel.add_theme_stylebox_override("panel", UiTheme.window_frame())
	_bag_panel.custom_minimum_size = Vector2(980, 560)
	_bag_panel.visible = false
	_bag_panel.visibility_changed.connect(_update_backdrop)
	_root_ui.add_child(_bag_panel)
	_pin(_bag_panel, Control.PRESET_CENTER)

	var main_v := VBoxContainer.new()
	_bag_panel.add_child(main_v)

	var header := HBoxContainer.new()
	main_v.add_child(header)

	var title := Label.new()
	title.text = "🎒 持ち物・クラフト・取引所"
	UiTheme.ink(title, UiTheme.HEADING, 21)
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
	_bag_status_lbl.text = "素材を集めて武器や料理を作り、取引所で売買できます。"
	UiTheme.ink(_bag_status_lbl, UiTheme.INK_SOFT)
	main_v.add_child(_bag_status_lbl)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	main_v.add_child(cols)

	_inv_list_box = _create_scroll_column(cols, "📦 持ち物")
	_craft_list_box = _create_scroll_column(cols, "🔨 クラフト")
	_market_list_box = _create_scroll_column(cols, "⚖ 取引所")

func _create_scroll_column(parent: Control, heading: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(300, 0)
	parent.add_child(card)
	var col_v := VBoxContainer.new()
	card.add_child(col_v)

	var lbl := Label.new()
	lbl.text = heading
	UiTheme.ink(lbl, UiTheme.HEADING, 17)
	col_v.add_child(lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col_v.add_child(scroll)

	var list_v := VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 7)
	scroll.add_child(list_v)
	return list_v

func _toggle_bag_panel() -> void:
	_bag_panel.visible = not _bag_panel.visible
	if _bag_panel.visible:
		_growth_panel.visible = false
		refresh_backend_data()

func refresh_backend_data() -> void:
	if character_id.is_empty():
		_bag_status_lbl.text = "保存なしで遊んでいるため、持ち物と取引所は使えません。"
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
		var eq_mark: String = "✔ " if int(item.get("is_equipped", 0)) == 1 else ""
		var lbl := Label.new()
		lbl.text = "%s%s ×%d" % [eq_mark, str(item.get("name", "")), int(item.get("quantity", 1))]
		if not eq_mark.is_empty():
			lbl.add_theme_color_override("font_color", UiTheme.GOOD)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.tooltip_text = lbl.text
		lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(lbl)

		var slot: String = str(item.get("equip_slot", ""))
		var inv_id: String = str(item.get("id", ""))
		var item_id: String = str(item.get("item_id", ""))
		if not slot.is_empty() and int(item.get("is_equipped", 0)) == 0:
			var eq_btn := Button.new()
			eq_btn.text = "装備"
			eq_btn.add_theme_font_size_override("font_size", 13)
			eq_btn.pressed.connect(func() -> void:
				_http_json("/api/inventory/equip", HTTPClient.METHOD_POST, {"character_id": character_id, "inventory_id": inv_id}, func(res: Dictionary) -> void:
					if zone_world != null and res.has("equipped_item_id"):
						zone_world.request_update_weapon(str(res["equipped_item_id"]))
					_bag_status_lbl.text = "✨ 装備を変更しました。"
					refresh_backend_data()
				)
			)
			row.add_child(eq_btn)

		if int(item.get("is_equipped", 0)) == 0:
			var sell_btn := Button.new()
			sell_btn.text = "80Gで出品"
			sell_btn.add_theme_font_size_override("font_size", 13)
			sell_btn.pressed.connect(func() -> void:
				_http_json("/api/market/list", HTTPClient.METHOD_POST, {
					"character_id": character_id,
					"item_id": item_id,
					"quantity": 1,
					"price_per_unit": 80
				}, func(_res: Dictionary) -> void:
					_bag_status_lbl.text = "⚖ 80Gで出品しました。"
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
		r_lbl.text = str(r["title"])
		box.add_child(r_lbl)
		var need_lbl := Label.new()
		need_lbl.text = "必要：%s" % str(r["need"])
		need_lbl.add_theme_font_size_override("font_size", 13)
		need_lbl.add_theme_color_override("font_color", UiTheme.INK_SOFT)
		box.add_child(need_lbl)
		var c_btn := Button.new()
		c_btn.text = "クラフトする"
		var rid: String = str(r["id"])
		c_btn.pressed.connect(func() -> void:
			_http_json("/api/craft", HTTPClient.METHOD_POST, {"character_id": character_id, "recipe_id": rid}, func(res: Dictionary) -> void:
				if bool(res.get("ok", false)):
					_bag_status_lbl.text = "🔨 クラフトに成功しました。熟練度 +25"
					_apply_backend_character_snapshot(res)
				else:
					_bag_status_lbl.text = "⚠ クラフトできません：" + str(res.get("error", "素材不足"))
			)
		)
		box.add_child(c_btn)

func _populate_market(data: Dictionary) -> void:
	for c in _market_list_box.get_children():
		c.queue_free()
	var listings: Array = data.get("listings", [])
	if listings.is_empty():
		var empty_l := Label.new()
		empty_l.text = "出品されている品物はありません。\n持ち物から出品できます。"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_color_override("font_color", UiTheme.INK_SOFT)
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
					_bag_status_lbl.text = "💰 購入しました。"
					if zone_world != null:
						zone_world.request_sync_gold()
					refresh_backend_data()
				else:
					_bag_status_lbl.text = "⚠ 購入できません：" + str(res.get("error", ""))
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
			UiTheme.color_button(_ult_btn, Color("8a4a9c"))
		else:
			_ult_btn.text = "🔒 奥義\n[3] Kで解放"
			UiTheme.color_button(_ult_btn, LOCKED)

func _on_stats_updated(s: Dictionary) -> void:
	_current_job = str(s.get("job", _current_job))
	_current_sp = int(s.get("skill_points", _current_sp))
	if s.get("learned_skills", {}) is Dictionary:
		_learned_skills = s["learned_skills"]

	var jname: String = str(GameData.JOBS.get(_current_job, GameData.JOBS["warrior"])["name"]).split(" ")[0]
	_stats_label.text = str(s.get("name", ""))
	_job_label.text = "Lv.%d　%s" % [int(s.get("level", 1)), jname]
	_wallet_label.text = "💰 %d G　　⭐ SP %d" % [int(s.get("gold", 0)), _current_sp]
	_hp_bar.max_value = maxi(1, int(s.get("max_hp", 100)))
	_hp_bar.value = int(s.get("hp", 100))
	_hp_text.text = "HP %d / %d" % [int(s.get("hp", 100)), int(_hp_bar.max_value)]
	UiTheme.color_bar(_hp_bar, Color("c9402f") if _hp_bar.ratio < 0.3 else Color("56a845"))
	_exp_bar.max_value = maxi(1, int(s.get("next_exp", 100)))
	_exp_bar.value = int(s.get("exp", 0))
	_exp_text.text = "EXP %d / %d" % [int(s.get("exp", 0)), int(_exp_bar.max_value)]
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
		UiTheme.color_button(_crouch_btn, Color("4b8a3c"))
	else:
		_crouch_btn.text = "⬇ しゃがみ [C/Ctrl]"
		UiTheme.color_button(_crouch_btn, Color("8f5a32"))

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
