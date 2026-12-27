class_name WeaponBuilder
extends RefCounted
## Held-weapon models, built in Blender (tools/blender/weapons.py -> assets/props/weapons.glb).
## Each mesh has the trigger hand's grip at the origin, the muzzle toward -Z and +Y up. Visuals only.

const PATH := "res://assets/props/weapons.glb"

## muzzle: where shots leave. fore: where the other hand holds it. long: shouldered, carried across the body.
const HOLD := {
	"mitten_popper": {"muzzle": Vector3(0, 0.068, -0.29), "fore": Vector3(-0.025, -0.045, 0.02), "long": false},
	"walleye_scattergun": {"muzzle": Vector3(0, 0.05, -0.85), "fore": Vector3(0, -0.02, -0.37), "long": true},
	"hotdish_hose": {"muzzle": Vector3(0, 0.018, -0.5), "fore": Vector3(0, -0.02, -0.32), "long": true},
	"opener_rifle": {"muzzle": Vector3(0, 0.056, -1.0), "fore": Vector3(0, -0.01, -0.29), "long": true},
	"tot_mortar": {"muzzle": Vector3(0, 0.062, -0.57), "fore": Vector3(0, -0.07, -0.3), "long": true},
	"hockey_stick": {"muzzle": Vector3(0, -0.12, -1.2), "fore": Vector3(0, 0.0, -0.34), "long": true},
}

static var _meshes := {}


static func mesh_for(id: String) -> Mesh:
	if _meshes.is_empty() and ResourceLoader.exists(PATH):
		var scene: Node = (load(PATH) as PackedScene).instantiate()
		for n in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(n.name)] = (n as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(id)


## Returns the weapon root (a MeshInstance3D, so it fits player.gd's `_held` slot) with a "Muzzle" marker.
static func build(id: String) -> MeshInstance3D:
	var root := MeshInstance3D.new()
	root.name = "Held_" + id
	root.mesh = mesh_for(id)
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = HOLD.get(id, {}).get("muzzle", Vector3(0, 0.04, -0.3))
	root.add_child(mk)
	return root
