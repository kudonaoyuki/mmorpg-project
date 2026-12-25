class_name SceneryFader
extends Node
## カメラと自分の間に入った木や建物を透けさせ、近くの看板の文字だけを表示する

const SEE_THROUGH: float = 0.80      # 建物など、面の重なりが少ない物
const SEE_THROUGH_LEAVES: float = 0.975 # 葉が何層も重なる木
const SEE_THROUGH_GREAT_TREE: float = 0.99  # 星降る大樹。葉が30層ほど重なる
const LABEL_NEAR: float = 7.5
const LABEL_FAR: float = 10.0

var world: Node = null
var _occluders: Array = []
var _labels: Array[Label3D] = []

## spheres: [[中心, 半径], ...]（ワールド座標。物の形をおおまかに覆う球）
func add_occluder(node: Node3D, spheres: Array, see_through: float = SEE_THROUGH) -> void:
	if node == null:
		return
	var meshes: Array = node.find_children("*", "GeometryInstance3D", true, false)
	if node is GeometryInstance3D:
		meshes.append(node)
	_occluders.append({"meshes": meshes, "spheres": spheres, "goal": see_through, "alpha": 0.0})

func add_label(label: Label3D) -> void:
	label.modulate.a = 0.0
	label.outline_modulate.a = 0.0
	label.visible = false
	_labels.append(label)

## center/radius の球が、カメラから target への視線をさえぎっているか
static func blocks_view(cam: Vector3, target: Vector3, center: Vector3, radius: float) -> bool:
	var to_cam := (cam - target).normalized()
	if (center - target).dot(to_cam) < radius * 0.35:
		return false
	return Geometry3D.get_closest_point_to_segment(center, target, cam).distance_to(center) < radius

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var player: Node3D = world.get_local_avatar() if world != null and world.has_method("get_local_avatar") else null
	if cam == null:
		return
	var step: float = clampf(delta * 7.0, 0.0, 1.0)
	for o in _occluders:
		var goal: float = 0.0
		if player != null:
			for s in o["spheres"]:
				if blocks_view(cam.global_position, player.global_position + Vector3(0.0, 0.9, 0.0), s[0], s[1]):
					goal = o["goal"]
					break
		var cur: float = o["alpha"]
		if is_equal_approx(cur, goal):
			continue
		cur = lerpf(cur, goal, step)
		if absf(cur - goal) < 0.01:
			cur = goal
		o["alpha"] = cur
		for m in o["meshes"]:
			m.transparency = cur
	for l in _labels:
		var a: float = 0.0
		if player != null:
			var dist := Vector2(l.global_position.x - player.global_position.x, l.global_position.z - player.global_position.z).length()
			a = 1.0 - smoothstep(LABEL_NEAR, LABEL_FAR, dist)
		l.visible = a > 0.02
		l.modulate.a = a
		l.outline_modulate.a = a
