class_name NpcLines
extends RefCounted
## Bank of short, original lines for generic NPCs. Every line has a stable ID. Legacy
## categories ("ped_gun") give "npc.<category>.<n>". Character categories contain a dot
## ("cheeto.greet") and give "<char>.<category>.<n>"; <char> is a directory under
## assets/audio/voices. Where assets/audio/voices/<char>/<id>.res exists, voice(id) returns the
## clip (unrecorded lines retain their subtitles). Never reorder or delete
## lines: append only, IDs are positional. NPC_LINE_AUDITION.md is generated from this.

const BANK := {
	"ped_gun": [
		"Don't shoot! I just got this coat!",
		"Whoa, easy, friend! It's a free country!",
		"Oh no, oh no, oh no!",
		"I only came out for milk!",
		"Take the sidewalk, it's yours!",
	],
	"ped_hit": [
		"Ow! What was that for?",
		"I'm calling my sister!",
		"This is why I stay home!",
		"Rude! Very rude!",
	],
	"carjack_victim": [
		"My car! Somebody help!",
		"Not the Buick's cousin! Take it, take it!",
		"I just got it detailed!",
		"The seat warmer's broken! You're welcome!",
	],
	"clerk_greet_food": [
		"Hi hon. What can I get you?",
		"Welcome in! Hot and squeaky today.",
		"Order up when you're ready, sweetheart.",
		"Cold out there. Something fried?",
	],
	"clerk_greet_guns": [
		"Welcome to Walleye Arms. Corks only, please.",
		"Looking for something loud or something louder?",
		"No refunds on regret.",
	],
	"clerk_weight_1": [
		"Back for more? Your jacket's getting cozy.",
		"Someone's been enjoying the curds.",
	],
	"clerk_weight_2": [
		"The booth's gonna need an extra inch for you.",
		"You're our best customer. Don't tell the others.",
	],
	"clerk_weight_3": [
		"Sir, the doorframe is nervous.",
		"We might need a bigger tray. And a bigger door.",
	],
	"clerk_thanks": [
		"Enjoy! Don't spill on the plaid.",
		"There you go. Mind the squeak.",
		"Eat up. I'll call it a workout.",
	],
	"clerk_poor": [
		"Hon, that's not enough. Even for a small basket.",
		"Come back when your wallet's happier.",
	],
	"clerk_robbed": [
		"Take it! It's mostly quarters!",
		"I have a family and a cat!",
		"The alarm's already going, genius.",
	],
	"cop_chase": [
		"Stop right there!",
		"You're not getting away in that thing!",
		"Dispatch, he's heading for the garage!",
	],
	"cop_stolen_car": [
		"That's a police cruiser! Hey!",
		"Somebody just took our ride!",
	],
	"bystander_idle": [
		"Cold enough for you?",
		"That dog gets better parking than I do.",
		"They don't make snowbanks like they used to.",
		"Did you hear the radio? Something about curds.",
	],
	"doris_chat": [
		"They say it'll snow again by Tuesday. They always say that.",
		"I knew your mother. She also couldn't park.",
		"That dog of yours has opinions, dear.",
		"The pie at the Hut used to have actual raisins.",
	],
	"bystander_alarm": [
		"Was that a siren? Oh, it's you.",
		"Somebody call someone!",
	],
	# ---- Johnny: extra job offers and reactions ----
	"johnny.job": [
		"Got something that pays. Don't ask where the money's from.",
		"Easy money. Well. Easy-ish. Okay, not easy.",
		"I've got a guy who knows a guy. Interested?",
		"Cash, no receipts, no questions.",
		"It's a small job. Smaller than your ambitions.",
		"Same deal as before. Try not to mess it up.",
	],
	"johnny.react": [
		"Not bad, kid. Not great. Not bad.",
		"You're getting good at this. That worries me.",
		"Cash is cash. Pleasure doing business.",
		"You didn't get caught. I'm proud. And suspicious.",
		"Next time, maybe fewer sirens.",
		"Nobody got hurt. Mostly.",
	],
	# ---- Cheeto, owner of Stoney's Bar and Grill ----
	"cheeto.greet": [
		"Welcome to Stoney's! Grab a stool, I'll be right with ya.",
		"Hey there, pal. First one's on the house. Kidding. Nothing's on the house.",
		"Well, look what the cat dragged in.",
		"Cheeto's the name, cold beer's the game.",
	],
	"cheeto.serve": [
		"Here you go, fresh and frosty.",
		"One cold one, comin' up.",
		"Sip it slow, friend.",
		"Hotdish special's still warm, if you're hungry.",
	],
	"cheeto.drunk": [
		"Easy there, buddy. You're listing to port.",
		"I'm gonna water that one down. For your own good.",
		"You okay? You're leaning on the jukebox.",
		"Aaron, you've got a bandana in your beer.",
		"Maybe a glass of water, eh?",
	],
	"cheeto.last_call": [
		"Last call! Finish 'em up, folks.",
		"Last call, Aaron. Make it a good one.",
		"Closing time. You don't have to go home, but you can't stay here.",
	],
	"cheeto.thanks": [
		"Appreciate it. Come back soon.",
		"You're a good egg.",
		"Thanks, pal. Tip jar's the one with the moose.",
	],
	"cheeto.robbed": [
		"Hey! That's the college fund!",
		"Take it, take it! Just don't touch the jukebox!",
		"I'm calling the cops. And your mother.",
	],
	"cheeto.poor": [
		"Short on cash? Come back when you're flush.",
		"I don't do tabs. Ask the guy in the corner.",
	],
	"cheeto.wanted": [
		"Cops outside? Not in my bar, pal.",
		"Go out the back. I didn't see you.",
	],
	# ---- Stoney's bartender and patrons ----
	"bartender.greet": [
		"What can I get ya?",
		"Pull up a stool.",
		"Cold one? Or something stronger?",
	],
	"bartender.serve": [
		"Here's your drink.",
		"Enjoy.",
		"That's a Minnesota Mule. Mostly ginger beer.",
	],
	"bartender.drunk": [
		"I think you've had enough, hon.",
		"Water's free. Take two.",
		"Do I need to call you a ride?",
	],
	"bartender.last_call": [
		"Last call, everybody.",
		"Lights up in ten.",
	],
	"bartender.robbed": [
		"Take the register, I get paid hourly!",
		"Please don't shoot the bar!",
	],
	"patron.idle": [
		"This jukebox only knows one song.",
		"Third time he's played that polka. Third time.",
		"Hockey's on. Don't talk to me.",
		"You're Aaron, from the radio. Say something funny.",
		"I'm not drunk. The floor is just slippery.",
		"Another round for the Wild fans. We need it.",
	],
	"patron.drunk": [
		"Aaron! Buddy! You're listing!",
		"Hey, somebody get this man a hotdish.",
		"Bold choice, mixing those.",
		"Lemme buy you a water.",
	],
	"patron.gun": [
		"Whoa, whoa, put that away, we're all friends.",
		"Not in here! This is a family bar. Sort of.",
		"I'll just be over here. Under the table.",
	],
	"patron.cheers": [
		"Skol!",
		"To the long winter!",
		"Cheers, and stay off the ice.",
	],
	# ---- Police officers ----
	"cop.warning": [
		"Hold it right there, citizen.",
		"Put the weapon away. Now.",
		"This is your only warning.",
		"Step away from the vehicle.",
	],
	"cop.chase": [
		"Pull over!",
		"Suspect is heading east, all units!",
		"You can't outrun the radio!",
		"Stop the car!",
		"I've got eyes on him!",
	],
	"cop.arrest": [
		"You're under arrest. Hands up.",
		"You have the right to remain silent. Use it.",
		"Come quietly, and I'll skip the lecture.",
		"Nice try. Cuffs are cold, sorry.",
	],
	"cop.lost": [
		"Lost him. Dispatch, I lost him.",
		"He's gone. Check the alley.",
		"Whoever that was, he's good.",
	],
	# ---- Ambient pedestrians, male voice ----
	"ped_m.greet": [
		"Hey there, how's it going?",
		"Mornin'! Or whatever it is.",
		"Hi, Aaron! Love the show.",
		"You betcha, nice day for it.",
	],
	"ped_m.weather": [
		"Gonna snow again, you watch.",
		"Only ten below. Practically shorts weather.",
		"I scraped my windshield with a credit card. Don't judge.",
		"Wind chill's the only thing with chill around here.",
	],
	"ped_m.nice": [
		"Oh, you go ahead, I'm in no rush.",
		"Sorry! I was in your way. Sorry!",
		"That's different. Oh well, ya know.",
		"Not too bad. Could be worse. Could be Wisconsin.",
	],
	"ped_m.gun": [
		"Whoa now, let's all calm down, okay?",
		"Is that real? Please don't. Thanks.",
		"I've got a casserole in the car, take that instead!",
	],
	"ped_m.car": [
		"Nice ride! Is it yours? Never mind.",
		"Watch it, you almost hit my dog!",
		"I'll just wait over here. Sorry!",
	],
	"ped_m.weight": [
		"You doing okay there, big guy?",
		"Hotdish treating you well, I see.",
		"That's a healthy winter layer, my friend.",
	],
	"ped_m.drunk": [
		"Aaron? You're swaying a little.",
		"Somebody had a happy hour.",
		"Want me to call you a cab?",
	],
	# ---- Ambient pedestrians, female voice ----
	"ped_f.greet": [
		"Oh hi, hon! Cold enough for ya?",
		"Well hello there!",
		"Aaron! I listen every morning.",
		"Hi! Don't slip, it's glare ice.",
	],
	"ped_f.weather": [
		"They say snow by Tuesday. They always say that.",
		"I put the boots on at the door. Always the boots.",
		"It's not the cold, it's the wind. Okay, it's the cold.",
		"Looks like a three-scarf day.",
	],
	"ped_f.nice": [
		"Oh, you go first. No, you. Really.",
		"Oh gosh, sorry, I wasn't looking!",
		"Oh, that's different. Well. Good for you!",
		"I'll pray for you. In a nice way.",
	],
	"ped_f.gun": [
		"Oh my goodness, put that away, dear!",
		"I'm going to pretend I didn't see that.",
		"Is that a real gun? Oh no.",
	],
	"ped_f.car": [
		"Slow down, there's kids around!",
		"Oh, that's a nice car. Is it stolen? Never mind.",
		"I'll wait. I'll wait. Go ahead.",
	],
	"ped_f.weight": [
		"You're looking well-fed, hon.",
		"The curds are working for you, I see.",
		"Hotdish weather, isn't it? Looks like you agree.",
	],
	"ped_f.drunk": [
		"Aaron, honey, are you all right?",
		"Somebody ought to walk you home.",
		"Oh dear. Drink some water, now.",
	],
	# ---- Doris ----
	"doris.greet": [
		"Well hello, dear.",
		"Oh, it's you. Come closer, I can't see.",
		"Aaron. Did you eat today?",
	],
	"doris.weight": [
		"You've filled out, dear. Good. You were a rail.",
		"My word, you're wider than my casserole dish.",
	],
	"doris.gun": [
		"Young man, put that away or I'll tell your mother.",
		"I've seen bigger, dear. Not much bigger.",
	],
	"doris.thanks": [
		"Bless you, dear. The pie smells perfect.",
		"You're a good boy. Better than your reputation.",
	],
	# ---- Vendor (Cold on Arrival) ----
	"vendor.greet": [
		"Morning. Got a minute for a favor?",
		"Hey, you the delivery guy?",
		"I'm starving. Hotdish, hot. That's all I ask.",
	],
	"vendor.thanks": [
		"Perfect, thank you! Here's your cut.",
		"Still warm! You're a lifesaver.",
		"Now that's service. Take the cash.",
	],
	# ---- Hot Hands Delivery (Rockville) ----
	"cheeto.hotdish": [
		"Hotdish, still warm! Johnny sent you? Co-op's got his envelope.",
		"That's the good tater tot. Tell Johnny we're square. Co-op has the rest.",
	],
	"oz.rockville": [
		"Whole new county. So many new smells.",
		"A bar with a dog-friendly floor. I approve.",
	],
	"vendor.cold": [
		"This is cold! I said hot. Hot!",
		"Did you walk it here through Canada?",
		"Lukewarm at best. I'll pay you half.",
	],
}


## A random line for a category as {"id", "text"}; stable per-index IDs, never empty.
static func pick(category: String, rng: RandomNumberGenerator = null) -> Dictionary:
	var lines: Array = BANK.get(category, [])
	if lines.is_empty():
		return {"id": "", "text": ""}
	var i := (rng.randi() if rng != null else randi()) % lines.size()
	return {"id": id_for(category, i), "text": str(lines[i])}


## Stable ID: "npc.<cat>.<n>" for legacy categories, "<cat>.<n>" for dotted character categories.
static func id_for(category: String, i: int) -> String:
	return "%s.%d" % [category, i] if category.contains(".") else "npc.%s.%d" % [category, i]


## Voice clip for an ID, or null when the line is subtitle-only. The ID prefix names the
## character directory under assets/audio/voices; the manifest links ID, text and clip.
static func voice(id: String) -> AudioStream:
	if id.begins_with("npc."):
		return null
	var path := "res://assets/audio/voices/%s/%s.res" % [id.get_slice(".", 0), id]
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null


## Match the speaker as well as the subtitle. Never borrow another character's clip.
static func for_subtitle(speaker: String, text: String) -> AudioStream:
	var prefix := speaker.to_lower().replace(" ", "_") + "."
	for cat: String in BANK:
		if cat.begins_with(prefix):
			var index := (BANK[cat] as Array).find(text)
			if index >= 0:
				var clip := voice(id_for(cat, index))
				if clip and clip.get_meta("dialogue_text", "") == text:
					return clip
	return null


static func all_ids() -> Array:
	var out := []
	for cat in BANK:
		for i in (BANK[cat] as Array).size():
			out.append(id_for(cat, i))
	return out


## Plain-text audition sheet: one line per ID.
static func audition_text() -> String:
	var s := "# NPC line audition sheet (unvoiced, original). One ID per line; cast later.\n"
	for cat in BANK:
		s += "\n## %s\n" % cat
		for i in (BANK[cat] as Array).size():
			s += "%s | %s\n" % [id_for(cat, i), BANK[cat][i]]
	return s
