class_name OverheadUi
extends RefCounted
## 頭上の名前・HPバー・看板の文字をまとめて作る。文字は高さ（m）で指定する

const FONT_PX: int = 56

## 横幅が残りHPで変わる頭上バー
class HpBar extends MeshInstance3D:
	static var _mat: ShaderMaterial
	var ratio: float = 1.0

	func _init(color: Color, width: float = 1.2) -> void:
		name = "HpBar"
		var q := QuadMesh.new()
		q.size = Vector2(1.2, 0.17)
		mesh = q
		scale = Vector3.ONE * (width / 1.2)
		if _mat == null:
			_mat = ShaderMaterial.new()
			_mat.shader = load("res://assets/shaders/hp_bar.gdshader")
			_mat.render_priority = 10
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		set_instance_shader_parameter("bar_color", color)

	func set_values(hp: int, max_hp: int) -> void:
		ratio = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
		set_instance_shader_parameter("fill", ratio)

## through_walls = true なら木や建物の手前に描く（人・敵・ダメージ用）
static func make_label(height_m: float, color: Color, through_walls: bool = false) -> Label3D:
	var l := Label3D.new()
	l.font = UiTheme.font(true)
	l.font_size = FONT_PX
	l.pixel_size = height_m / float(FONT_PX)
	l.outline_size = 26
	l.modulate = color
	l.outline_modulate = Color(0.13, 0.08, 0.05)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.no_depth_test = through_walls
	if through_walls:
		l.render_priority = 12
		l.outline_render_priority = 11
	return l
