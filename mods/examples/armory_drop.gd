extends Node
## A world mod: a glowing crate by the start that hands over every weapon once.

var game: Node


func setup(g: Node) -> void:
	game = g
	var spot: Vector3 = game.player.global_position + Vector3(4, 0, 0)
	var crate := Interactable.new()
	crate.id = "mod_armory"
	crate.prompt = "Open the crate"
	crate.radius = 2.5
	crate.position = spot
	add_child(crate)
	CharacterBuilder.mesh(crate, CharacterBuilder.box(Vector3(1.0, 0.6, 0.7)), Vector3(0, 0.3, 0), CharacterBuilder.mat(Color(0.9, 0.7, 0.2), 0.5, 0.6))
	crate.triggered.connect(func(_i: Interactable) -> void:
		for id: String in Weapons.ORDER:
			if Weapons.is_item(id):
				game.player.grant_weapon(id, int(Weapons.DEFS[id]["cap"]))
		crate.active = false
		crate.hide()
		game.hud.show_hint("Armed to the mittens. Hold Tab to pick."))
