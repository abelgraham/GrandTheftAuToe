extends Node
## A tick mod: every car Aaron drives gets a higher top speed.

var game: Node
var _tuned := {}


func setup(g: Node) -> void:
	game = g


func _physics_process(_delta: float) -> void:
	var car: Node = game.player.in_vehicle
	if car == null or _tuned.has(car):
		return
	_tuned[car] = true
	car.params = car.params.duplicate()   # params may be shared between cars of one kind
	car.params["max_speed"] = float(car.params["max_speed"]) * 1.4
