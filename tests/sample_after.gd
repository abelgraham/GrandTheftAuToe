extends Node
## Test helper: runs after the camera has moved, so both positions belong to the same frame.
var rig: Node3D
var target: Node3D
var lo := INF
var hi := -INF


func _init() -> void:
	process_priority = 1000


func _process(_delta: float) -> void:
	var d: float = rig.cam.global_position.distance_to(target.get_global_transform_interpolated().origin)
	lo = minf(lo, d)
	hi = maxf(hi, d)
