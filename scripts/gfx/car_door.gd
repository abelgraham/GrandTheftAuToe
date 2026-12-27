class_name CarDoor
extends Node3D
## The driver's door swinging while someone gets in or out. The car bodies are one moulded shell, so
## this is a painted door that exists only for the moment it is open, over a dark doorway.

var _hinge: Node3D


static func swing(car: Node3D, paint: Color, hold := 0.55) -> CarDoor:
	var door := CarDoor.new()
	door._build(paint)
	car.add_child(door)
	door._play(hold)
	return door


func _build(paint: Color) -> void:
	var skin := CharacterBuilder.mat(paint, 0.3)
	var dark := CharacterBuilder.mat(Color(0.03, 0.03, 0.035), 0.9)
	var glass := CharacterBuilder.mat(Color(0.3, 0.46, 0.58), 0.1)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(0.02, 0.6, 1.0)), Vector3(-0.962, 0.66, 0.15), dark)   # the doorway
	_hinge = Node3D.new()
	_hinge.position = Vector3(-0.985, 0.0, -0.38)
	add_child(_hinge)
	CharacterBuilder.mesh(_hinge, CharacterBuilder.box(Vector3(0.08, 0.62, 1.06)), Vector3(0, 0.66, 0.53), skin)
	CharacterBuilder.mesh(_hinge, CharacterBuilder.box(Vector3(0.02, 0.5, 0.92)), Vector3(0.05, 0.66, 0.53), dark)   # inner card
	CharacterBuilder.mesh(_hinge, CharacterBuilder.box(Vector3(0.04, 0.36, 0.78)), Vector3(0.02, 1.16, 0.5), glass)
	CharacterBuilder.mesh(_hinge, CharacterBuilder.box(Vector3(0.06, 0.05, 0.86)), Vector3(0.02, 1.36, 0.5), skin)
	CharacterBuilder.mesh(_hinge, CharacterBuilder.box(Vector3(0.05, 0.05, 0.16)), Vector3(-0.055, 0.84, 0.86), dark)   # handle


func _play(hold: float) -> void:
	var t := create_tween()
	t.tween_property(_hinge, "rotation:y", deg_to_rad(-68.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(hold)
	t.tween_property(_hinge, "rotation:y", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)
