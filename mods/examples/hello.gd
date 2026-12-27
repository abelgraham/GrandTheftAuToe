extends RefCounted
## The smallest mod: a message, some cash and a key binding (H tops up $50).
## Copy it into your mods folder (see MODDING.md) to try it.


func setup(game: Node) -> void:
	game.hud.show_hint("Hello from a mod. Press H for $50.")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_H
	if not InputMap.has_action("mod_hello"):
		InputMap.add_action("mod_hello")
		InputMap.action_add_event("mod_hello", key)
	var listener := Listener.new()
	listener.game = game
	game.add_child(listener)


class Listener extends Node:
	var game: Node

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("mod_hello"):
			game.get_node("/root/Economy").add_cash(50)
			game.hud.show_hint("+$50")
