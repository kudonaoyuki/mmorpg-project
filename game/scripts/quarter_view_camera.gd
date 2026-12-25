class_name QuarterViewCamera
extends Camera3D
## フル3Dクォータービュー（斜め見下ろし箱庭視点）カメラコントローラー
## プレイヤーを滑らかに追従し、マウスホイールでのズームイン・アウトに対応します

var target_node: Node3D = null
var zoom_distance: float = 17.5
const MIN_ZOOM: float = 10.0
const MAX_ZOOM: float = 28.0
const PITCH_DEG: float = -48.0

func _ready() -> void:
	fov = 40.0
	current = true
	_apply_preview_pose()

func _apply_preview_pose() -> void:
	var rad := deg_to_rad(absf(PITCH_DEG))
	var offset := Vector3(0.0, sin(rad) * zoom_distance, cos(rad) * zoom_distance)
	position = Vector3(0.0, 0.8, 2.0) + offset
	look_at(Vector3(0.0, 0.8, 2.0), Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_distance = clampf(zoom_distance - 1.2, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_distance = clampf(zoom_distance + 1.2, MIN_ZOOM, MAX_ZOOM)

func _process(delta: float) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	var focus_pos: Vector3 = target_node.global_position + Vector3(0.0, 0.9, 0.0)
	var rad := deg_to_rad(absf(PITCH_DEG))
	var desired_offset := Vector3(0.0, sin(rad) * zoom_distance, cos(rad) * zoom_distance)
	var desired_pos := focus_pos + desired_offset
	global_position = global_position.lerp(desired_pos, clampf(delta * 8.5, 0.0, 1.0))
	look_at(focus_pos, Vector3.UP)
