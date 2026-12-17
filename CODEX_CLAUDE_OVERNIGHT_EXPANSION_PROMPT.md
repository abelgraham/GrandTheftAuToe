# Overnight expansion pass

Codex: You are the director of this project. Keep using the current repository, project context, and everything I have already told you. Continue managing work already in progress. I am going to sleep; use your judgment and do not wait for routine design decisions from me.

Give Claude the implementation assignment below, supplying the relevant current context, repository instructions, architecture, active work, and files it should own. Coordinate with any agents already running so they do not overwrite each other. You retain responsibility for integration, review, and validation. This is an additional development pass, not a replacement for my existing instructions.

## Assignment for Claude

Spend approximately one hour of active work making this existing game more playable, varied, and alive. Implement changes in the actual project. Inspect what already works, extend it, and make sensible decisions without waiting for me. Keep the established setting, characters, humor, visual direction, and control conventions. Use the engine and tooling already present.

Aim for completed gameplay loops connected to the map. Start with the systems that unlock the most features, then add content through them. Adapt scope to what the codebase can support in the time available. Do not spend the hour producing only a plan, an empty framework, or disconnected demonstrations.

### Map, interiors, and businesses

- Expand the existing map with connected streets, alleys, parking, landmarks, and useful destinations. Make added space serve exploration, missions, encounters, or escape routes. Keep traffic, navigation, collision, and performance usable.
- Add more stores with distinct signs, interiors, NPCs, and interactions. Reuse modular assets intelligently while giving businesses their own identities.
- Add a restaurant where the player can enter, order food, pay, and eat.
- Make the existing cheese curd place enterable and functional: counter, menu or ordering interaction, staff, seating, and purchasable cheese curds. Locate the existing business and preserve its identity instead of duplicating it under a new name.
- Prefer seamless interiors in the same world: walk through the door and remain in control, without a loading screen or scene transition. Use the current world's streaming or visibility systems if available. Make entrances, camera behavior, collision, and NPC navigation work. If a building requires a fallback transition, identify that limitation in the handoff.

### Missions and NPC interactions

- Add several small, complete missions using different activities: a delivery or errand, a vehicle theft or getaway, a store robbery, and an NPC favor or conversation with a consequence are useful candidates.
- Build on the existing mission system. Give each completed mission a clear start, objective, progress feedback, success and failure handling, reward, and clean reset or completion state. Vary the activity and situation, not merely the destination.
- Connect missions to the new businesses and expanded streets. Include some exploration, dialogue, and noncombat activity alongside crime.
- Add contextual NPC interactions: greetings, short dialogue choices, purchases, mission offers, refusal, fear, fleeing, and reactions to threats, theft, or nearby police. Match the game's established tone and avoid making every NPC behave identically.
- Prefer a few playable missions over many unfinished markers. Keep dialogue and mission content easy to extend through the project's existing conventions.

### Vehicles, aiming, robberies, and police

- Implement or improve carjacking: identify an occupied vehicle, approach it, trigger the interaction, remove or displace its driver, and transfer control cleanly. Handle occupied seats, interrupted actions, and exiting without duplicating occupants or trapping the player.
- Let the player steal and drive police vehicles. Preserve their distinct appearance and supported vehicle features. Connect theft to the existing police or wanted system so it has a visible consequence.
- Make holding the RIGHT MOUSE BUTTON aim while on foot. Use the existing weapon and camera systems, with an appropriate aiming pose, crosshair, camera adjustment, and reduced movement where suitable. Release to return to normal. Check interaction with firing, menus, dialogue, vehicle controls, and cursor capture. Preserve existing bindings wherever possible.
- Make store robberies playable using those systems: threaten the clerk while aiming, get a contextual reaction, take available cash or loot, trigger the appropriate alarm or police response, and escape. Include interruption and recovery behavior so repeated inputs or returning later do not break the store or reward unlimited money.
- Keep these changes consistent with the existing game rules and mission logic.

### Models, rigging, and the weight gag

- Improve models and rigging where they most visibly support this pass: NPCs, storefronts, interiors, vehicles, and player actions. Favor compatible, reusable assets and targeted improvements over replacing the entire art pipeline.
- Improve animation and poses for aiming, talking, entering vehicles, sitting, and eating where feasible. Check rig compatibility, orientation, scale, clipping, and material consistency. Label temporary assets honestly.
- Add a lighthearted weight gain and loss gag tied to gameplay. Buying and eating restaurant food or cheese curds should gradually increase weight; activity over time should gradually reduce it. Use bounded, tunable values so the change is noticeable during play without becoming a grind or a serious nutrition simulator.
- Make weight visibly affect the player model, preferably with supported blend shapes or bone adjustments. Keep the head, hands, clothing, weapons, and animations coherent, and preserve reliable movement and collision. Use a restrained temporary visual solution if a proper deformation is beyond this pass, and state what remains unfinished.
- Add brief feedback or occasional NPC remarks so the joke lands. Save weight through the existing persistence system if available. Keep its mechanical effects modest unless the game already has a suitable system.

### Work sequence and completion

1. Briefly inspect repository instructions, current changes, controls, map, mission systems, and active assignments. Establish a baseline and coordinate file ownership with Codex.
2. Choose a realistic order. A strong first complete loop is entering the cheese curd shop, buying and eating food, seeing the weight gag, robbing the shop using right-click aiming, stealing a vehicle, and escaping police. Then broaden map content, missions, NPC variety, and visual polish as time allows.
3. Work autonomously for roughly 60 minutes of actual development. Do not idle to fill time. Reserve the final portion for integration and verification. If blocked, pursue another useful part and document the blocker. Leave partial work isolated and the project in a runnable state.
4. Run the available engine validation, build checks, and relevant gameplay smoke tests. Check interiors and exits, aiming and firing, carjacking and police vehicle control, purchase and robbery money changes, mission completion and failure, weight bounds and appearance, and save/load where affected. If both story and multiplayer are present, respect their existing separation and verify affected shared behavior, including server authority where needed.
5. Report to Codex what actually works, changed files, how to reach new content, controls, validation results, remaining limitations, and the best next tasks. Distinguish implemented-and-tested features from untested or partial work. Provide screenshots or short captures if the existing tools support them.

Codex: Review and integrate Claude's work, resolve conflicts, and check the resulting game. Keep unrelated changes and existing work intact. Use the project's established checkpoint or commit workflow. Do not install paid services, make purchases, rewrite project history, or publish/deploy this pass unless my existing instructions already authorize it. Leave me a concise morning handoff describing what I can play and where to find it.
