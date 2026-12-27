# Modding Grand Theft AuToe

Story mode runs your own GDScript. Online free roam never loads mods.

**A mod is real code with the same access to your computer as the game. Only install mods you trust.**

## 1. Your first mod

1. Open the mods folder. Create it if it is not there.

   | How you run the game | Folder |
   | --- | --- |
   | Linux | `~/.local/share/godot/app_userdata/St. Cloud- Aaron & Oz/mods/` |
   | Flatpak Godot | `~/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/St. Cloud- Aaron & Oz/mods/` |
   | Windows | `%APPDATA%\Godot\app_userdata\St. Cloud- Aaron & Oz\mods\` |
   | From the source folder | `mods/` in the project also works |

   In the Godot editor, *Project > Open User Data Folder* takes you there. The web build has no mods folder.

2. Save this as `10_hello.gd`:

   ```gdscript
   extends RefCounted

   func setup(game: Node) -> void:
       game.hud.show_hint("My first mod")
   ```

3. Start or continue a story game. The message appears.

Rules:

- `setup(game)` is required. `game` is the running story scene.
- Extend `RefCounted` for one-off changes, or `Node` if you need `_process`, `_physics_process` or input. A `Node` mod is added under `game/Mods` for you.
- Files load in name order. Names beginning with `_` are skipped.
- A mod that does not compile, or has no `setup`, is named on screen and skipped. A crash inside your own code stops that call only; watch the console.
- Indent with tabs, as GDScript does everywhere else.

Ready examples are in `mods/examples/`. They are not loaded from there; copy one up a level.

## 2. What `game` gives you

| Member | What it is |
| --- | --- |
| `game.player` | Aaron (`Player`) |
| `game.dog` | Oz (`DogCompanion`) |
| `game.hud` | heads-up display; `show_hint(text, urgent)` |
| `game.cam_rig` | the camera (`CameraRig`: `yaw`, `pitch`, `add_kick(pitch, shake)`) |
| `game.world` | the built town (`WorldBuilder`, has the road `graph`) |
| `game.actors` | parent node for people and interactables |
| `game.johnny`, `game.doris`, `game.lookout` | story characters |

Coordinates are metres. `-Z` is north, `+X` is east, the ground is `y = 0`.

| Area | Roughly |
| --- | --- |
| Downtown St. Cloud | around (0, 0, 0) |
| Rockville | x -520 to -320 |
| Sauk Rapids | x 154 to 250 |
| Sky Central airport | x 260 to 560, z -98 to 98 |
| Minneapolis | z 300 to 520 |
| MSP airport | z 690 to 880 |

## 3. Player

```gdscript
var p: Player = game.player
p.teleport_to(Vector3(-30, 0.1, -6.5))   # leaves any vehicle or aircraft first
p.grant_weapon("opener_rifle", 20)        # ids in Weapons.ORDER
p.equip("opener_rifle")
p.tumble.hurt(25.0)                       # health is p.tumble.health, 0..100
p.in_vehicle                              # the Vehicle he drives, or null
p.flying                                  # the Aircraft he pilots, or null
p.add_weight(0.2)                         # Aaron gets bigger
```

Signals: `vehicle_changed(seated)`, `weapon_changed(id)`, `prompt_changed(text)`, `hint(text)`, `shot_result(result)`, `weight_changed(w, tier_up)`, `ate(item_name)`, `drunk_changed(level)`.

## 4. Money, police, saving

These are autoloads. From a mod they are available by name.

```gdscript
Economy.add_cash(100)
Economy.spend(40)          # false if he cannot afford it
Economy.cash
Wanted.heat                # stars, 0..6
Wanted.commit_crime("car_theft", game.player.global_position, true, "a mod")
Wanted.reset()
Wanted.enabled = false     # police ignore him
SaveManager.flags["my_mod_done"] = true   # saved with the game
SaveManager.save_game()
```

Crime ids are the keys of `GameConfig.CRIMES`. You may add your own entry:

```gdscript
GameConfig.CRIMES["loud_mod"] = {"label": "Being loud", "heat": 1, "points": 1.0, "cap": 2}
```

(If your Godot version refuses to change a constant dictionary, use an existing id.)

## 5. Things in the world

A thing Aaron can use with **E**:

```gdscript
var it := Interactable.new()
it.id = "my_thing"
it.prompt = "Poke it"
it.radius = 2.5
it.hold_time = 0.0                        # above 0: hold E
it.position = Vector3(-26, 0, -6)
it.triggered.connect(func(_i): game.hud.show_hint("Poked"))
game.actors.add_child(it)
```

A visible box:

```gdscript
CharacterBuilder.mesh(it, CharacterBuilder.box(Vector3(1, 1, 1)), Vector3(0, 0.5, 0),
    CharacterBuilder.mat(Color(0.8, 0.2, 0.2), 0.6))
```

A car (position, heading in radians, paint, name, owned, traffic, style):

```gdscript
game._make_car(Vector3(-20, 0.1, -3), PI / 2.0, Color.RED, "Mod car", true, false, "muscle")
```

Styles are listed in `VehicleBuilder.STYLES`.

An aircraft (`"plane"` or `"heli"`):

```gdscript
var a := Aircraft.new("heli")
a.position = Vector3(-10, 0.1, -6)
game.add_child(a)
```

A person:

```gdscript
var ped = game._make_ped("my_ped", "Sven", "ped", Vector3(-20, 0, -8), Color(0.2, 0.4, 0.8))
ped.say_line("Ope, sorry there.")
```

Members that begin with `_` (`_make_car`, `_make_ped`) are internal and may change between versions.

## 6. Groups

`get_tree().get_nodes_in_group(name)`:

| Group | Contents |
| --- | --- |
| `vehicles` | every car |
| `aircraft` | planes and helicopters |
| `pedestrians`, `officers` | people |
| `police_units` | police cars and officers on a call |
| `interactables` | everything with an E prompt |

## 7. Tuning

Read `scripts/core/game_config.gd` (speeds, police, world locations), `scripts/core/weapons.gd` (damage, range, price) and `Vehicle.params` (handling). A car's `params` dictionary can be shared, so `duplicate()` it before changing one car.

Adding a weapon at run time is not supported: its model and hold are built into the game.

## 8. Models

Game models are built by the Python scripts in `tools/blender/` and exported to `assets/props/`. To change one, edit the script and run, from the project folder:

```bash
flatpak run --filesystem="$PWD" org.blender.Blender -b --python "$PWD/tools/blender/weapons.py" -- "$PWD/assets/props/weapons.glb"
```

A weapon mesh keeps its grip at the origin with the muzzle toward -Z. `WeaponBuilder.HOLD` says where the muzzle and the other hand go. This needs the source project, not an exported build.

## 9. Testing a change

Scripts in `tests/` run without a window:

```bash
godot --headless --path . -s tests/mod_loader_test.gd
```

## 10. Limits

- Mods can break saves. Back up `save.json` in the user data folder first.
- Names here reflect the current source and are not a stable API.
- F12 (or F10) opens the built-in mod menu for money, weapons, police, cars and travel without writing code.
