class_name MissionData
extends RefCounted
## Mission content lives here (data only). Step types:
##   dialogue   - done when subtitles finish
##   event      - done when Missions.notify(event) is called
##   reach      - player within `radius` of LOC[pos] (vehicle_ok allows driving)
##   clear_heat - done once heat has been cleared
## Hooks (on_enter/on_exit) are named callables registered by the game scene.

const PAST_DUE := {
	"id": "past_due",
	"title": "Past Due",
	"rollback": true,  # arrest returns to the last checkpoint
	"reward": GameConfig.MISSION_REWARD,
	"steps": [
		{"id": "call", "type": "dialogue", "text": "Johnny is calling...", "say": [
			["Johnny", "Aaron. Chair payment's due. Three hundred."],
			["Aaron", "I'm a broadcaster, Johnny. Rockin' 101, WHMH. I deal in content."],
			["Johnny", "You deal in unemployment. Go get the money."], ["Oz", "Three hundred? Oh, geez. How many walks is that, then?"],
		]},
		{"id": "move", "type": "event", "event": "moved", "checkpoint": true, "spawn": "start",
			"text": "Walk 10 m: WASD to move, Shift to sprint, Space to jump"},
		{"id": "look", "type": "event", "event": "looked",
			"text": "Look around with the mouse"},
		{"id": "oz", "type": "event", "event": "oz_called", "on_enter": "oz_wander", "pos": "oz_wander",
			"text": "Oz is sulking at a snowbank. Press Q to call him",
			"say": [["Aaron", "Oz. Oz! Come on, buddy."], ["Oz", "Oh, I was just reading the snow there."]]},
		{"id": "door", "type": "event", "event": "interact:station_door", "pos": "station_door",
			"text": "Check the old station door (E)",
			"say": [["Aaron", "Let's see if my key still works."]]},
		{"id": "travel", "type": "reach", "pos": "pawn_approach", "radius": 8.0, "vehicle_ok": true,
			"checkpoint": true, "spawn": "start", "on_enter": "reset_car",
			"text": "Get to Lucky Loop Pawn. Walk, or take Corey's blue Buick (E)",
			"say": [
				["Aaron", "Locked. Of course. Shit."],
				["Johnny", "Pawn shop on the west side. Crooked promo cash in an envelope."],
				["Johnny", "Corey's Buick is out front. He's in Florida. Key's under the bumper."],
			]},
		{"id": "distract", "type": "event", "event": "distracted:lookout", "pos": "lookout",
			"checkpoint": true, "spawn": "pawn_approach", "on_enter": "reset_pawn",
			"text": "A lookout guards the envelope. Press F to send Oz at him",
			"say": [["Aaron", "Oz. Do the thing. Be annoying."], ["Oz", "Well, I learned from the best, didn't I."]]},
		{"id": "grab", "type": "event", "event": "interact:envelope", "pos": "envelope",
			"on_exit": "envelope_taken",
			"text": "Grab the envelope (E) while Oz keeps him busy. Press F to re-distract",
			"say": [["Aaron", "Good boy."], ["Oz", "Good boy, huh? I'd take a cut, though."]]},
		{"id": "escape", "type": "clear_heat",
			"text": "Lose the cops: break line of sight and stay hidden",
			"say": [
				["Doris", "Hello, 911? A man in a bandana just robbed the pawn shop!"],
				["Johnny", "Cops? Run, you beautiful idiot!"],
			]},
		{"id": "deliver", "type": "event", "event": "interact:johnny_door", "pos": "johnny_door",
			"on_exit": "pay_due", "on_enter": "johnny_waits",
			"text": "Bring Johnny the $300 (E at his door). Or, if you dare: [T] toss the rubber rooster",
			"say": [["Johnny", "I'm home. Come on over, and don't get followed."]]},
		{"id": "epilogue", "type": "dialogue", "text": "Johnny is talking...", "say": [
			["Johnny", "Three hundred. Exactly. I'm... genuinely impressed."],
			["Aaron", "Oz did most of the work."], ["Oz", "I take payment in cheese curds, then."],
			["Johnny", "Don't let it go to his head. Ring me (J) when you want more work."],
			["Johnny", "And go home. The Steel Toe Morning Show needs two hundred dollars, and I'm cohosting."],
		]},
	],
}


## Quiet beats (see scripts/world/aaron_home.gd). Each plays once, when it happens.
const HOME_ENDING := [
	["Johnny", "That's two hundred. That's first month, chief."],
	["Aaron", "...Huh."],
	["Johnny", "You all right?"],
	["Aaron", "First time my name's on a door and it isn't masking tape."],
	["Johnny", "Well. Don't get weird. Put the coffee on."],
	["Oz", "So this one's ours? We don't gotta be quiet in it?"],
	["Aaron", "Bark at whatever you want, bud."],
	["Oz", "Okay. I'll save it, then."],
]
const CHAIR_ENDING := [
	["Johnny", "New bearings. Listen to that."],
	["Aaron", "I don't hear anything."],
	["Johnny", "Yeah. Isn't it great?"],
	["Oz", "How am I s'posed to know you're comin', now?"],
	["Johnny", "...You can ride up front."],
]
## Things to look at in Aaron's house: id -> exchanges before and after the home is his. They take turns.
const HOME_LOOKS := {
	"jersey": {
		"before": [[["Aaron", "Granite, number seventeen. One whole shift."]], [["Oz", "Smells like a fella who tried real hard."]]],
		"after": [[["Aaron", "Looks better, hanging in my own house."]]],
	},
	"board": {
		"before": [[["Aaron", "'Do not say emu.'"], ["Oz", "Emu."], ["Johnny", "He can say it. He's a dog."]]],
		"after": [[["Aaron", "I left 'get two hundred' up there. I like lookin' at it."]]],
	},
	"couch": {
		"before": [[["Oz", "I'm not allowed up there. I'm up there a lot."]]],
		"after": [[["Oz", "My couch. You can sit. Ask first."]]],
	},
	"bed": {
		"before": [[["Aaron", "Sleeping in my coat. Just until it warms up. So, May."]]],
		"after": [[["Aaron", "Slept right through the plow. First time in years."]], [["Oz", "He talked in his sleep. Did the weather."]]],
	},
}


## Builds a repeatable theft job for one of GameConfig.JOB_SPOTS.
static func make_job(spot: Dictionary, payout: int) -> Dictionary:
	return {
		"id": "job_" + str(spot.get("name", "item")),
		"title": "Odd Job",
		"rollback": false,
		"reward": payout,
		"spot": spot,
		"steps": [
			{"id": "go", "type": "reach", "pos_vec": spot["pos"], "radius": 25.0, "vehicle_ok": true,
				"on_enter": "spawn_job_item",
				"text": "Johnny's tip: head to the %s" % spot["label"],
				"say": [["Johnny", NpcLines.pick("johnny.job")["text"]], ["Aaron", aaron_text("mission.odd_job")]]},
			{"id": "steal", "type": "event", "event": "interact:job_item", "pos_vec": spot["pos"],
				"on_exit": "job_item_taken",
				"text": "Hold E to steal the %s" % spot["label"]},
			{"id": "escape", "type": "clear_heat", "text": "Stay out of sight until the heat is gone"},
			{"id": "fence", "type": "event", "event": "interact:fence", "pos": "garage_fence",
				"on_enter": "enable_fence", "on_exit": "pay_job",
				"text": "Sell the goods at the garage (E)"},
		],
	}


## Favors NPCs ask for in conversation (see scripts/world/favors.gd).
static func make_favor(kind: String) -> Dictionary:
	if kind == "doris_pie":
		return {
			"id": "favor_doris_pie", "title": "Doris's Pie", "rollback": false, "reward": 35,
			"steps": [
				{"id": "pie_enter", "type": "event", "event": "entered:diner",
					"text": "Doris wants pie: go into the Hotdish Hut"},
				{"id": "pie_buy", "type": "event", "event": "bagged:pie",
					"text": "Buy a Slice of Pie at the counter (it'll be bagged, don't eat it)"},
				{"id": "pie_deliver", "type": "reach", "pos": "doris", "radius": 3.5, "vehicle_ok": false,
					"on_exit": "pie_delivered", "text": "Take the pie to Doris"},
			],
		}
	if kind == "cold_arrival":
		return {
			"id": "cold_arrival", "title": "Cold on Arrival", "rollback": false, "reward": 40,
			"steps": [
				{"id": "cold_enter", "type": "event", "event": "entered:diner",
					"text": "A vendor at The Clearing wants a hot order: go into the Hotdish Hut",
					"say": [["Johnny", "A guy at The Clearing wants hotdish. Hot."], ["Aaron", "Across the river?"], ["Oz", "Please tell me we're takin' the bridge, then."]]},
				{"id": "cold_buy", "type": "event", "event": "bagged:hotdish",
					"text": "Buy a Tater Tot Hotdish (it gets bagged, don't eat it)"},
				{"id": "cold_deliver", "type": "reach", "pos": "cold_vendor", "radius": 3.5, "vehicle_ok": false,
					"on_exit": "cold_delivered", "text": "Take it to the vendor at The Clearing in Sauk Rapids. Either bridge works"},
			],
		}
	if kind == "hot_hands":
		return {
			"id": "hot_hands", "title": "Hot Hands Delivery", "rollback": false, "reward": 60,
			"steps": [
				{"id": "hot_enter", "type": "event", "event": "entered:diner",
					"text": "Cheeto at Stoney's in Rockville wants hotdish: go into the Hotdish Hut",
					"say": [["Johnny", "Cheeto's out in Rockville. Needs hotdish at Stoney's, hot. Co-op owes him an envelope too."], ["Aaron", "Rockville? That's a drive."], ["Oz", "Oh, Highway 23. Window down. Yah, sure."]]},
				{"id": "hot_buy", "type": "event", "event": "bagged:hotdish",
					"text": "Buy a Tater Tot Hotdish (it gets bagged, don't eat it)"},
				{"id": "hot_bar", "type": "event", "event": "entered:stoneys", "on_exit": "hot_at_bar",
					"text": "Drive west on Highway 23 to Stoney's Bar and Grill in Rockville"},
				{"id": "hot_coop", "type": "reach", "pos": "rockville_coop", "radius": 7.0, "vehicle_ok": false,
					"on_exit": "hot_got_envelope", "text": "Cheeto says the Rockville Co-op has a cash envelope for Johnny. Pick it up"},
				{"id": "hot_return", "type": "reach", "pos": "johnny_home", "radius": 4.0, "vehicle_ok": false,
					"text": "Take the Co-op envelope back to Johnny in St. Cloud"},
			],
		}
	return {}


## The short side jobs Johnny hands out with J, in rotation after the odd job. Each has a start,
## an objective with feedback, a way to fail, a reward and a clean reset (see Game._side_job_*).
const SIDE_JOBS := ["curds_run", "hold_up", "getaway"]


static func make_side_job(kind: String) -> Dictionary:
	match kind:
		"curds_run":
			return {
				"id": "job_curds_run", "title": "Curds Run", "rollback": false, "reward": 45,
				"steps": [
					{"id": "curds_enter", "type": "event", "event": "entered:curd_shop",
						"text": "Johnny's hungry: go into the Cheese Curd Emporium",
						"say": [["Johnny", "Get my curds. No drive-by snacking."], ["Aaron", "You think I'd eat your curds?"], ["Oz", "Oh, now he's asking me to lie."]]},
					{"id": "curds_buy", "type": "event", "event": "bagged:curds",
						"text": "Buy a Basket of Squeaky Curds at the counter"},
					{"id": "curds_deliver", "type": "reach", "pos": "johnny_home", "radius": 4.0, "vehicle_ok": false,
						"text": "Deliver the curds to Johnny. Don't eat anything on the way!",
						"on_exit": "curds_delivered",
						"say": [["Johnny", "Can I hear the bag squeak?"], ["Aaron", "That's my seat belt."], ["Oz", "Ope, that was me. I'm excited."]]},
				],
			}
		"hold_up":
			return {
				"id": "job_hold_up", "title": "Hold-Up", "rollback": false, "reward": 60,
				"steps": [
					{"id": "hold_rob", "type": "event", "event": "robbed:curd_shop",
						"text": "Rob the Cheese Curd Emporium: aim (hold right mouse) at the clerk, then empty the register (hold E)",
						"say": [["Johnny", "The Emporium's till is full."], ["Aaron", "They'll know my voice."], ["Oz", "Maybe try your indoor voice, there."]]},
					{"id": "hold_escape", "type": "clear_heat", "text": "Lose the cops"},
					{"id": "hold_home", "type": "reach", "pos": "safehouse", "radius": 6.0, "vehicle_ok": true,
						"text": "Get back to the safehouse"},
				],
			}
		"getaway":
			return {
				"id": "job_getaway", "title": "Getaway Driver", "rollback": false, "reward": 80,
				"steps": [
					{"id": "get_jack", "type": "event", "event": "carjacked",
						"text": "Carjack a car off the road (E on a stopped car)",
						"say": [["Johnny", "Steal me something quiet."], ["Aaron", "How quiet?"], ["Oz", "One without a podcast, ideally. Yah."]]},
					{"id": "get_drive", "type": "reach", "pos": "garage_fence", "radius": 7.0, "vehicle_ok": true, "need_jacked": true,
						"text": "Drive the stolen car to the garage (it has to be that car)",
						"say": [["Johnny", "Bring it to the garage."], ["Aaron", "What's that smell?"], ["Oz", "Somebody left fries. Uff da. I'm on it."]]},
					{"id": "get_cool", "type": "clear_heat", "text": "Shake the cops"},
				],
			}
	return {}


# Pre-rendered Piper dialogue. Unvoiced lines retain the subtitle cue.
const VOICES := {
	"Three hundred? Oh, geez. How many walks is that, then?": preload("res://audio/dialogue/oz0.res"),
	"Oh, I was just reading the snow there.": preload("res://audio/dialogue/oz1.res"),
	"Well, I learned from the best, didn't I.": preload("res://audio/dialogue/oz2.res"),
	"Good boy, huh? I'd take a cut, though.": preload("res://audio/dialogue/oz3.res"),
	"I take payment in cheese curds, then.": preload("res://audio/dialogue/oz4.res"),
	"Fine. I'll just guard this exact spot here.": preload("res://audio/dialogue/oz5.res"),
	"Ope. You had me at walk.": preload("res://audio/dialogue/oz6.res"),
	"Shotgun. And crack the window a smidge, would ya.": preload("res://audio/dialogue/oz7.res"),

	"Aaron. Chair payment's due. Three hundred.": preload("res://audio/dialogue/johnny0.res"),
	"You deal in unemployment. Go get the money.": preload("res://audio/dialogue/johnny1.res"),
	"Pawn shop on the west side. Crooked promo cash in an envelope.": preload("res://audio/dialogue/johnny2.res"),
	"Cops? Run, you beautiful idiot!": preload("res://audio/dialogue/johnny4.res"),
	"I'm home. Come on over, and don't get followed.": preload("res://audio/dialogue/johnny5.res"),
	"Three hundred. Exactly. I'm... genuinely impressed.": preload("res://audio/dialogue/johnny6.res"),
	"Don't let it go to his head. Ring me (J) when you want more work.": preload("res://audio/dialogue/johnny7.res"),
	"Got a lead. Easy money. Probably.": preload("res://audio/dialogue/johnny8.res"),
	"I'm a broadcaster, Johnny. Rockin' 101, WHMH. I deal in content.": preload("res://audio/dialogue/aaron0.res"),
	"Oz. Oz! Come on, buddy.": preload("res://audio/dialogue/aaron1.res"),
	"Let's see if my key still works.": preload("res://audio/dialogue/aaron2.res"),
	"Locked. Of course. Shit.": preload("res://audio/dialogue/aaron3.res"),
	"Oz. Do the thing. Be annoying.": preload("res://audio/dialogue/aaron4.res"),
	"Good boy.": preload("res://audio/dialogue/aaron5.res"),
	"Oz did most of the work.": preload("res://audio/dialogue/aaron6.res"),
}


# The exported game only reads local resources. Older saves and ungenerated
# lines keep using the original recordings.
const AARON_MANIFEST := "res://assets/audio/voices/aaron/manifest.json"
const MANIFESTS := {
	"Aaron": AARON_MANIFEST,
	"Oz": "res://assets/audio/voices/oz/manifest.json",
	"Johnny": "res://assets/audio/voices/johnny/manifest.json",
}
static var _texts := {}
static var _paths := {}


static func _load_voice(speaker: String) -> void:
	if _texts.has(speaker):
		return
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTS[speaker]))
	_texts[speaker] = {}
	_paths[speaker] = {}
	for line in manifest["lines"]:
		_texts[speaker][line["id"]] = line["text"]
		_paths[speaker][line["text"]] = line["audio"]


static func aaron_text(id: String) -> String:
	_load_voice("Aaron")
	return _texts["Aaron"][id]


static func voice_for(speaker: String, text: String) -> AudioStream:
	if MANIFESTS.has(speaker):
		_load_voice(speaker)
		var path: String = _paths[speaker].get(text, "")
		if not path.is_empty() and ResourceLoader.exists(path):
			var clip := load(path) as AudioStream
			if clip and clip.get_meta("dialogue_text", "") == text:
				return clip
	var banked := VoiceBank.find(speaker, text)
	if banked:
		return banked
	var npc_clip := NpcLines.for_subtitle(speaker, text)
	return npc_clip if npc_clip else VOICES.get(text)
