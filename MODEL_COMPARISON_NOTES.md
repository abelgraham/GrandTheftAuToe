# Rockville vs St. Cloud: vehicles and props (notes, 2026-12-17)

Screenshots: `~/.local/state/GrandTheftAuToe/rockville-compare/` (`cars_3q`, `cars_side`, `cars_wheel`, `stcloud_car_3q`, `rv_bench`, `rv_lamp`, `sc_lamp_dumpster`, `sc_street`). Regenerate with `~/.local/bin/gta-virtual-test -s tests/rockville_model_compare_test.gd -- OUT_DIR`. `cars_3q.png` puts a `VehicleBuilder` sedan in the next bay beside a Rockville parked car.

## Vehicles
**Rockville parked cars** (`RockvilleTown._parked_car`, 5 of them: 3 in the public lot, 2 in Stoney's lot):
- Built from three batched boxes: a 4.4 x 0.9 x 1.9 body slab, a 2.3 x 0.7 x 1.7 cabin box and a snow slab. Nothing else.
- No wheels, no glass, no lights, no bumpers, no grille, no door lines, no mirrors, no plates. The cabin sits flat on the body like a lunch box.
- One brown paint colour each, no variety of body style, all facing yaw 0.
- Collider is 1.1 m tall, not the 1.5 m car height, so a player can clip a hand over the roof line.
- Reads as a placeholder next to the real car (see `cars_3q.png`). This is the "unusable blocks" complaint.

**St. Cloud cars** (`VehicleBuilder`, 4 body styles plus pickup and plow, shared by story, traffic and free roam):
- Wheels with whitewalls, glass with a visible interior, tail and head lights, bumpers, door seams and handles, roof snow, grille slats, rounded body edges from `ShapeKit`, a plate.
- Good enough to sit next to, but still blocky when you look closely.

**Rockville traffic** is fine: driving cars on the road graph are the real `Vehicle` models.

**Missing in Rockville:** no pickups, plows or farm vehicles parked at farms, the gas stop or the Co-op, though `VehicleBuilder` already has pickup and plow styles that suit the setting.

### Fix plan (vehicles)
1. Replace `_parked_car` with static (non-driving) `VehicleBuilder.build(style, colour)` instances. Use `FREE_ROAM_STYLES` for variety, vary colour and yaw by a few degrees, put snow on the roof, and give each a unique plate. Keep a car-sized collider (1.9 x 1.5 x 4.7). A 123-mesh Buick x 5 is acceptable; use a parked variant without the interior and seats to halve that.
2. Park a pickup at the farm, a plow at the Fire Hall, a pickup and a sedan at the St. Augusta stop, and one car at the Co-op.
3. Reuse the same helper in St. Cloud wherever cars are boxes (check `town_models_east.gd` and the east lots).

### St. Cloud cars can also be better
Seen in `stcloud_car_3q.png`:
- Slab sides with no wheel arches, so the tyres sit in the body like discs. Cut or fake arches (dark arch rings behind the tyre).
- No mirrors, no antenna (the radio car should have one), no wipers.
- Flat red boxes for tail lights and one flat box for the headlights. Add lens shapes and a night glow.
- Glass is one dark pane. Add pillars, a lighter tint on the top edge and a windscreen wiper line.
- Bumpers are plain white boxes. Add a slight chrome material and a number plate recess.
- Add exhaust steam at idle (it is winter), a dirt or salt-spray gradient along the lower body, and Minnesota-flavoured bumper stickers.
- Wheels: add hub detail and a tread pattern change when steering.
- Same 4.7 m footprint on every style. Allow small length differences (wagon longer, Cutlass shorter) only if the handling tests and collision keep passing.

## Props
**Rockville** (`rockville_town.gd`, batched boxes):
- Benches: one 1.8 x 0.8 x 0.6 brown block with a snow slab on top. No seat, back or legs. See `rv_bench.png`.
- Lamps: a thin box pole, a flat glowing panel and a snow cap. St. Cloud uses a cylinder pole and a globe light.
- Mailbox: a 0.7 x 1.4 x 0.7 blue block. Flagpole is a box with a box flag. Truck scale, town stone and the sign posts are plain blocks.
- Most of the "furniture" is a single solid box with a label, so nothing reads as an object.

**St. Cloud** (`map_detail.gd`, `world_builder._lamp`):
- Bench: seat, back and two legs in two materials. Lamp: cylinder pole and a glowing globe. Dumpster: body and lid, labelled.
- Still basic: no hydrants, mailboxes, newspaper boxes, bike racks, trash cans, planters or bollards, and the same bench and dumpster repeat everywhere.

### Fix plan (props)
1. Build one shared prop kit (`scripts/world/prop_kit.gd`) from `ShapeKit` rounded shapes with MultiMesh batching: bench, lamp, hydrant, mailbox, trash can, newspaper box, bollard, picnic table, hay bale, gas pump, fence gate, tractor. Use it from both `map_detail.gd` and `rockville_town.gd` so the two areas match.
2. Replace Rockville's boxes with kit pieces. Keep each footprint as a single collider.
3. Add the missing small props along both Main Streets, then check mesh counts (Rockville is at about 3,460 meshes for the whole world and 76 MultiMesh batches).

## Process notes
- The Rockville build is local, uncommitted and unpublished, so these defects are not live yet.
- Do this before publishing Rockville: the parked cars and benches are the first things a player sees in the square and at Stoney's door.
- Suggested split for a fleet: one worker for the vehicle kit (`vehicle_builder.gd` plus a parked-car helper), one for the prop kit and its use in both towns, one for tests and screenshots. Keep `vehicle_styles_test`, `shape_kit_test` and the mesh-count budgets green.
