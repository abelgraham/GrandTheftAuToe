class_name ModLoader
extends Node
## Story-mode mods: every *.gd in user://mods (and res://mods when run from source) that extends
## RefCounted or Node and has `setup(game)` is created once the world exists. See MODDING.md.
## Mods are ordinary GDScript with the game's full access: only install ones you trust. Not used online.

const DIRS := ["user://mods", "res://mods"]

var loaded := {}     # file path -> instance
var failed := {}     # file path -> reason


static func start(game: Node) -> ModLoader:
	var loader := ModLoader.new()
	loader.name = "Mods"
	game.add_child(loader)
	loader.load_all(game)
	return loader


func load_all(game: Node, dirs: Array = DIRS) -> void:
	for dir: String in dirs:
		if not DirAccess.dir_exists_absolute(dir):
			continue   # no mods folder yet: nothing to say about it
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()   # load order is the file name order: 10_first.gd, 20_second.gd
		for file: String in files:
			if file.get_extension() == "gd" and not file.begins_with("_"):
				load_mod(game, dir.path_join(file))


func load_mod(game: Node, path: String) -> bool:
	var script := load(path) as GDScript
	if script == null or not script.can_instantiate():
		failed[path] = "does not compile (see the console)"
		return _complain(game, path)
	var mod: Variant = script.new()
	if mod == null or not mod.has_method("setup"):
		failed[path] = "has no setup(game) function"
		if mod is Node:
			mod.free()
		return _complain(game, path)
	if mod is Node:
		(mod as Node).name = path.get_file().get_basename()
		add_child(mod)
	loaded[path] = mod
	mod.setup(game)
	return true


func _complain(game: Node, path: String) -> bool:
	push_warning("Mod %s %s" % [path, failed[path]])
	if game.get("hud") != null:
		game.hud.show_hint("Mod %s %s" % [path.get_file(), failed[path]], true)
	return false
