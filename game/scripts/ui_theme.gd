class_name UiTheme
extends RefCounted
## 画面全体の書体・色・部品の見た目（木の枠・羊皮紙・金の縁取り）
## hud()＝冒険中に出ている板（濃い木に明るい文字） / window()＝開く画面（羊皮紙に濃い文字）

const INK := Color("4a2f1b")        # 羊皮紙の上の文字
const INK_SOFT := Color("7a5a3c")
const CREAM := Color("fff3d6")      # 木の上の文字
const GOLD := Color("e3b155")
const GOLD_TEXT := Color("ffdc85")
const WOOD := Color("7b4e2c")
const WOOD_DARK := Color("3a2417")
const PARCHMENT := Color("f5e6c5")
const PARCHMENT_CARD := Color("fdf4dc")
const HEADING := Color("9a4a1c")    # 羊皮紙の上の見出し
const GOOD := Color("3c7a34")

static var _fonts: Dictionary = {}
static var _boxes: Dictionary = {}
static var _themes: Dictionary = {}

static func font(bold: bool = false) -> Font:
	if not _fonts.has(bold):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["BIZ UDPGothic", "Yu Gothic UI", "Meiryo", "Hiragino Sans", "Noto Sans CJK JP", "Noto Sans JP"])
		f.font_weight = 700 if bold else 400
		f.generate_mipmaps = true
		_fonts[bold] = f
	return _fonts[bold]

## 木の枠・金の線・中の面を1枚の絵に描き、どの大きさにも伸ばせる枠にする
static func frame(fill: Color, border: Color, border_w: float, radius: float, padding: Vector2, gold: bool = true, sheen: float = 0.0) -> StyleBoxTexture:
	var key := "%s|%s|%s|%s|%s|%s|%s" % [fill.to_html(), border.to_html(), border_w, radius, padding, gold, sheen]
	if _boxes.has(key):
		return _boxes[key]
	var n: int = 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var half := float(n) * 0.5
	var gold_w: float = 1.6 if gold else 0.0
	for y in range(n):
		for x in range(n):
			var q := Vector2(absf(float(x) + 0.5 - half), absf(float(y) + 0.5 - half)) - Vector2.ONE * (half - radius)
			var d: float = radius - (Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0))
			var v: float = float(y) / float(n)
			var c: Color
			if d < border_w:
				c = border.darkened(0.35) if d < 1.4 else border.lightened(0.10 * (1.0 - v) + 0.05 * sin(float(x + y * 2) * 0.9))
			elif d < border_w + gold_w:
				c = GOLD.lightened(0.18 * (1.0 - v))
			else:
				c = fill.lightened(sheen * (0.5 - v)) if v < 0.5 else fill.darkened(sheen * (v - 0.5))
				c = c.darkened(0.10 * clampf(1.0 - (d - border_w - gold_w) / 4.0, 0.0, 1.0))
			c.a = (fill.a if d >= border_w + gold_w else 1.0) * clampf(d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, c)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.set_texture_margin_all(minf(radius + border_w * 0.5 + 3.0, 30.0))
	sb.content_margin_left = padding.x
	sb.content_margin_right = padding.x
	sb.content_margin_top = padding.y
	sb.content_margin_bottom = padding.y
	_boxes[key] = sb
	return sb

## 丸い部品（スマホ用スティック）
static func disc(fill: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = WOOD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 16
	return sb

static func window_frame() -> StyleBox:
	return frame(PARCHMENT, WOOD, 9.0, 16.0, Vector2(26, 22))

static func board_frame() -> StyleBox:
	return frame(Color(WOOD_DARK, 0.96), WOOD, 4.0, 12.0, Vector2(14, 11))

static func _button_style(t: Theme, type: String, fill: Color, pad: Vector2) -> void:
	t.set_stylebox("normal", type, frame(fill, fill.darkened(0.45), 1.5, 8.0, pad, true, 0.25))
	t.set_stylebox("hover", type, frame(fill.lightened(0.14), fill.darkened(0.35), 1.5, 8.0, pad, true, 0.25))
	t.set_stylebox("pressed", type, frame(fill.darkened(0.20), fill.darkened(0.55), 1.5, 8.0, pad, true, -0.15))
	t.set_stylebox("disabled", type, frame(Color("a3937c"), Color("7d6f5c"), 1.5, 8.0, pad, false))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_color("font_color", type, CREAM)
	t.set_color("font_hover_color", type, Color.WHITE)
	t.set_color("font_pressed_color", type, GOLD_TEXT)
	t.set_color("font_focus_color", type, CREAM)
	t.set_color("font_disabled_color", type, Color("efe4d0"))
	t.set_color("font_outline_color", type, Color(0.16, 0.09, 0.04, 0.8))
	t.set_constant("outline_size", type, 4)

## ボタンを1つだけ別の色にする（攻撃＝赤、回復＝緑など）
static func color_button(btn: Button, fill: Color) -> void:
	var pad := Vector2(8, 5)
	btn.add_theme_stylebox_override("normal", frame(fill, fill.darkened(0.5), 1.5, 10.0, pad, true, 0.28))
	btn.add_theme_stylebox_override("hover", frame(fill.lightened(0.14), fill.darkened(0.4), 1.5, 10.0, pad, true, 0.28))
	btn.add_theme_stylebox_override("pressed", frame(fill.darkened(0.2), fill.darkened(0.6), 1.5, 10.0, pad, true, -0.15))

static func color_bar(bar: ProgressBar, fill: Color) -> void:
	bar.add_theme_stylebox_override("fill", frame(fill, fill.darkened(0.35), 1.0, 7.0, Vector2.ZERO, false, 0.45))

static func ink(label: Label, color: Color, size: int = 0) -> void:
	label.add_theme_color_override("font_color", color)
	if size > 0:
		label.add_theme_font_size_override("font_size", size)
		label.add_theme_font_override("font", font(true))

static func _base(text: Color, panel: StyleBox) -> Theme:
	var t := Theme.new()
	t.default_font = font(true)
	t.default_font_size = 15
	t.set_color("font_color", "Label", text)
	t.set_color("default_color", "RichTextLabel", text)
	t.set_font("normal_font", "RichTextLabel", font(true))
	t.set_font("bold_font", "RichTextLabel", font(true))
	t.set_font_size("normal_font_size", "RichTextLabel", 14)
	t.set_font_size("bold_font_size", "RichTextLabel", 14)
	t.set_stylebox("panel", "PanelContainer", panel)
	_button_style(t, "Button", Color("8f5a32"), Vector2(12, 6))
	_button_style(t, "OptionButton", Color("8f5a32"), Vector2(12, 7))

	var field := frame(Color("fffaf0"), Color("a5794a"), 2.0, 7.0, Vector2(10, 6), false)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", frame(Color("ffffff"), GOLD, 2.5, 7.0, Vector2(10, 6), false))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color("9b8468"))
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.6))

	t.set_stylebox("panel", "PopupMenu", frame(PARCHMENT_CARD, WOOD, 4.0, 8.0, Vector2(10, 8)))
	t.set_stylebox("hover", "PopupMenu", frame(Color("e9c98a"), Color("c79a52"), 1.0, 5.0, Vector2(4, 2), false))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_constant("v_separation", "PopupMenu", 8)

	t.set_stylebox("background", "ProgressBar", frame(Color("2a1a11"), Color("1a0f09"), 1.5, 7.0, Vector2.ZERO, false))
	t.set_stylebox("fill", "ProgressBar", frame(Color("5fae4c"), Color("3c7a34"), 1.0, 7.0, Vector2.ZERO, false, 0.45))
	t.set_color("font_color", "ProgressBar", Color.WHITE)
	t.set_color("font_outline_color", "ProgressBar", Color(0.12, 0.07, 0.04))
	t.set_constant("outline_size", "ProgressBar", 5)
	t.set_font_size("font_size", "ProgressBar", 13)

	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, frame(Color("d9c096"), Color("b99a68"), 1.0, 5.0, Vector2(5, 5), false))
		t.set_stylebox("grabber", kind, frame(WOOD, WOOD_DARK, 1.0, 5.0, Vector2(5, 5), false))
		t.set_stylebox("grabber_highlight", kind, frame(WOOD.lightened(0.15), WOOD_DARK, 1.0, 5.0, Vector2(5, 5), false))
		t.set_stylebox("grabber_pressed", kind, frame(GOLD, WOOD_DARK, 1.0, 5.0, Vector2(5, 5), false))

	t.set_stylebox("panel", "TabContainer", frame(Color("ecd8ae"), Color("a5794a"), 2.0, 8.0, Vector2(14, 12), false))
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	t.set_stylebox("tab_selected", "TabContainer", frame(Color("b5532c"), WOOD_DARK, 1.5, 8.0, Vector2(18, 8), true, 0.2))
	t.set_stylebox("tab_unselected", "TabContainer", frame(Color("c9a878"), Color("8f6a40"), 1.5, 8.0, Vector2(18, 8), false))
	t.set_stylebox("tab_hovered", "TabContainer", frame(Color("d9ba8a"), Color("8f6a40"), 1.5, 8.0, Vector2(18, 8), false))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", CREAM)
	t.set_color("font_unselected_color", "TabContainer", INK)
	t.set_color("font_hovered_color", "TabContainer", INK)
	t.set_constant("side_margin", "TabContainer", 6)
	return t

static func hud() -> Theme:
	if not _themes.has("hud"):
		_themes["hud"] = _base(CREAM, board_frame())
	return _themes["hud"]

static func window() -> Theme:
	if not _themes.has("window"):
		_themes["window"] = _base(INK, frame(PARCHMENT_CARD, Color("c49a5e"), 2.0, 9.0, Vector2(13, 9), false))
	return _themes["window"]
