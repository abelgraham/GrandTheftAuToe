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
	"ped_bump": [
		"Ope! Sorry, sorry, my fault!",
		"Ope, just gonna scoot by ya there.",
		"Ope! Didn't see ya. Heck.",
		"Whoops! Pardon me, hon!",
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
		"Whole new county. Oh, so many new smells.",
		"A bar with a dog-friendly floor. Oh, that's real nice.",
	],
	"vendor.cold": [
		"This is cold! I said hot. Hot!",
		"Did you walk it here through Canada?",
		"Lukewarm at best. I'll pay you half.",
	],
	# ---- Granite Valley Credit Union (BankRobbery). Append only; IDs are positional. ----
	"brenda.hesitate": [
		"Oh. Oh, jeez.",
		"Hon, I think you've got the wrong window.",
	],
	"brenda.comply": [
		"Okay. Okay, you betcha, take it.",
		"Oh, for heaven's sake. Here. Don't drop any.",
	],
	"brenda.after": [
		"Well. That's going in the newsletter.",
		"Thirty-one years and I've never had to use the good pen for this.",
	],
	"brenda.cooldown": [
		"Back already? We're still picking up the pens.",
	],
	"kayla.hesitate": [
		"Wait, is that a real... it's a cork gun. It's a cork gun. Right?",
		"Um. I'm not allowed to do this. Is anybody allowed to do this?",
	],
	"kayla.comply": [
		"Okay! Okay okay okay! Drawer's open, sorry, sorry!",
		"I'm just the Thursday girl! Take it!",
	],
	"kayla.after": [
		"I'm going to need a minute. And a hotdish.",
	],
	"kayla.cooldown": [
		"I'm, uh, on break. A really long one.",
	],
	"gordy.hesitate": [
		"Hmph. Forty years in banking, and now this.",
		"Son, there's a form for that.",
	],
	"gordy.comply": [
		"Fine. Fine. Don't scratch the counter.",
		"It's not even my money. Take it, uff da.",
	],
	"gordy.after": [
		"I was retiring Friday. Now I'm retiring Thursday.",
	],
	"gordy.cooldown": [
		"The drawer's mostly lint at this point.",
	],
	"randy.watch": [
		"Afternoon.",
		"Sir, house rules. Weapons stay in the coat.",
	],
	"randy.warn": [
		"Sir. Sir. Put that away, please.",
		"Easy now. Let's not do anything un-Minnesotan.",
	],
	"randy.draw": [
		"Drop it. I mean it. Ope, drop it!",
		"That's far enough, buddy!",
	],
	"randy.surrender": [
		"Okay, okay, hands are up. Nobody's getting a medal today.",
		"I make eleven dollars an hour. You can have the bank.",
	],
	"randy.hit": [
		"Ow. Uff da.",
	],
	"randy.cooldown": [
		"You again. I've got my eye on you. Both of them.",
	],
	"randy.repeat": [
		"Not twice, buddy. I've been waiting for you.",
		"Oh, I remember you. Hands where I can see them.",
	],
	"halvorsen.hesitate": [
		"Now, let's all just... let's visit about this.",
		"I'm sure we can come to an arrangement. A calm one.",
	],
	"halvorsen.comply": [
		"The vault. Right. Of course. Mind the step.",
		"This is going to be a very awkward meeting with corporate.",
	],
	"halvorsen.cooldown": [
		"We're closed for... reflecting.",
	],
	"customer.panic": [
		"Ope! Everybody down, I guess!",
		"I just came in to deposit a check!",
		"Oh, for crying out loud.",
		"Not on a Thursday.",
	],
	"customer.flee": [
		"I'm calling somebody! Somebody!",
		"Nope. Nope nope nope.",
	],
	"customer.after": [
		"Well. That was something.",
		"Do you suppose they'll still take my check?",
	],
	"aaron.bank": [
		"Everybody stay calm. This is a robbery.",
		"Nobody move. Nobody uff-da.",
	],
	# ---- Minnesotan contextual lines. Category -> voice is in CAT_VOICE; IDs are "<category>.<n>".
	# Understated, polite, dry. Append only. ----
	"oz.bump": [
		"Ope. That one was on us. Mostly.",
		"I'd like it noted that I stayed out of that, there.",
		"We could just say it was the ice, then.",
	],
	# Bumps and near misses (pedestrian voices)
	"bump_dale": [
		"Ope! Sorry there, didn't see ya.",
		"Oh, you bet, you go ahead. I'll just stand here.",
		"Ope, just gonna sneak past ya.",
		"Well, that's different.",
		"Oh, for cripes' sake. No, no, my fault.",
		"Uff da. Close one.",
	],
	"bump_judy": [
		"Oh! Ope, sorry, hon.",
		"Oh, I'm fine. I'm fine. You're fine? Good.",
		"No, you go. Really. I insist. Go.",
		"Well, that was a surprise.",
		"Sorry, sorry. I was in my own little world.",
		"Uff da, my heart.",
	],
	"bump_kyle": [
		"Ope, my bad, dude.",
		"Whoa. Okay. That's, uh, that's fine.",
		"Sorry, sorry. Wasn't lookin'.",
		"You good? Yeah. You're good.",
	],
	"bump_apology_dale": [
		"No no, that's on me. I shouldn't have been standing there.",
		"Sorry about that. I'll be over here. Being out of the way.",
		"Oh, don't worry about it. Happens.",
	],
	"bump_apology_judy": [
		"Oh, it's no trouble. Truly. I've got a bruise from worse.",
		"Don't give it a thought, dear.",
		"That's all right. We'll call it even.",
	],
	"bump_irritated_dale": [
		"Well. That wasn't real nice.",
		"I'm not gonna say anything. I'm just gonna think it.",
		"Oh, for cripes' sake.",
		"Okay. That's twice now.",
	],
	"bump_irritated_judy": [
		"I'm sure you didn't mean it. Mostly sure.",
		"Hm. Well. That's different.",
		"I'm going to take a real deep breath here.",
		"Some people. I won't say who.",
	],
	# Repeated harassment escalation: tier 1 (polite), 2 (firm), 3 (done being nice)
	"bump_harass_dale_1": [
		"Say, could you maybe not? Thanks.",
		"Hey, friend. Little personal space, if it's no bother.",
	],
	"bump_harass_dale_2": [
		"Okay, now I'm asking real nicely.",
		"I'm gonna need you to quit that. Real quick.",
	],
	"bump_harass_dale_3": [
		"That's it. I'm calling somebody. I mean it this time.",
		"I was raised to be polite, and you are testing that.",
	],
	"bump_harass_judy_1": [
		"Oh, that's, um. Could you not? Thank you, dear.",
		"I'd rather you didn't. But thank you for asking. Wait, you didn't ask.",
	],
	"bump_harass_judy_2": [
		"Now that's enough of that, young man.",
		"I will use my purse. Don't think I won't.",
	],
	"bump_harass_judy_3": [
		"That's it. I know your mother. I know your mother's church.",
		"Officer! Officer, over here, please!",
	],
	# Threats from civilians when pushed
	"bump_threat_dale": [
		"I've got a snowblower and nothing to lose. Back off.",
		"Don't make me take my gloves off.",
		"I'll tell you what, I will park behind you and not move.",
	],
	"bump_threat_judy": [
		"I've got a hotdish and I'm not afraid to use it.",
		"I will write a letter. A strongly worded one.",
		"One more step and I'm telling the whole congregation.",
	],
	# Ambient conversations between two people. Pairs interleave a0,b0,a1,b1,... (see PAIRS).
	"ambient_pair_snow_a": [
		"Gonna get some snow tonight, they say.",
		"Well, we could use it.",
		"Oh, I'd say that's a stretch.",
	],
	"ambient_pair_snow_b": [
		"Oh, is that right.",
		"We could not. But I'll take it.",
		"Yeah, well. It's not the worst.",
	],
	"ambient_pair_parking_a": [
		"Did you see how he parked that thing?",
		"I'm just saying. Two spots.",
		"Should we leave a note? A nice one?",
	],
	"ambient_pair_parking_b": [
		"I did. I'm choosing not to talk about it.",
		"Well. That's one way to do it.",
		"Oh, a real nice one. With a little smiley.",
	],
	"ambient_pair_hotdish_a": [
		"You bringing the hotdish Sunday?",
		"The tater tot one. Not the other one.",
		"Okay. That's different but fine.",
	],
	"ambient_pair_hotdish_b": [
		"I might do something a little different this time.",
		"Oh, you bet. Obviously. Wouldn't dare.",
		"Don't tell Karen about the cream of mushroom.",
	],
	"ambient_pair_lake_a": [
		"Ice is about eighteen inches out at the lake.",
		"I only drove out a little. Just to check.",
		"Well. I'll keep an eye out. From shore.",
	],
	"ambient_pair_lake_b": [
		"You didn't drive out on it again.",
		"A little is how it starts.",
		"That's what we're all doing. Out of respect.",
	],
	# Bank. Teller (Marge), guard (Corey), manager (Lowell), civilians
	"bank_teller_greet": [
		"Welcome in. Be right with ya.",
		"Hi there. Just fill out the slip, hon.",
	],
	"bank_teller_robbed": [
		"Oh. Oh my. Well. Here you go.",
		"I'll just, um. Get the drawer. Okay.",
		"I'm gonna need you to be real careful with that.",
		"The dye packs are in there. I'm just saying.",
		"Please don't. I've got a hot dish in the oven. At home.",
	],
	"bank_teller_alarm": [
		"I'm pressing the button, now. Just so you know.",
		"I didn't touch anything. That's the alarm doing that.",
	],
	"bank_teller_after": [
		"Well, that was something.",
		"I'm gonna sit down here for a second.",
		"Don't worry, dear, I'll fill out the incident form. Again.",
	],
	"bank_guard_challenge": [
		"Hold on there, friend. Real quick.",
		"Now, let's not do anything silly.",
		"Sir. Ma'am. Whoever you are. Put it down.",
	],
	"bank_guard_hurt": [
		"Ope. Okay. That's not great.",
		"Nobody told me about this part.",
		"Oh, for cripes' sake, I'm two years from retirement.",
	],
	"bank_guard_flee": [
		"I'm gonna go check on something outside. Be right back.",
		"That's above my pay grade, to be honest.",
	],
	"bank_manager_panic": [
		"Everybody stay calm. I'm calm. We're all calm.",
		"The vault is on a time lock. Which is, uh, great news.",
		"Please don't hurt the tellers. They're on break soon.",
	],
	"bank_manager_after": [
		"I will be filing a report. Three reports.",
		"This is gonna be a long afternoon.",
	],
	"bank_civ_panic": [
		"Oh geez. Oh geez, oh geez.",
		"I only came in to deposit a check!",
		"Everybody just stay where you are. Real quiet.",
		"I knew I should've used the drive-up.",
		"Uff da. Uff da. Uff da.",
	],
	"bank_civ_after": [
		"Well. That's different.",
		"I'm not telling my wife about this. She'll worry.",
		"Did that really just happen?",
	],
	# Carjacking. Driver reacts, then bystanders.
	"carjack_driver_dale": [
		"Hey! That's my Buick! Oh, for cripes' sake.",
		"Take it, take it, just mind the clutch.",
		"I just got the oil changed!",
		"There's a casserole in the back. Mind it.",
	],
	"carjack_driver_judy": [
		"Oh! Oh, now, that's my car!",
		"You'll want to be careful, the heater sticks.",
		"Well, I never. Go on then. Don't scratch it.",
	],
	"carjack_witness": [
		"Somebody call someone. Real quick.",
		"Ope, that car was moving. Wasn't it?",
		"That's not how you ask to borrow a car.",
	],
	# Police (Officer Nygaard)
	"cop_warn": [
		"Now, let's all just take a minute here.",
		"I'm gonna ask you to put that down. Please.",
		"You're making this harder than it needs to be, friend.",
	],
	"cop_pursuit": [
		"Pull over there. Real nice and easy.",
		"Oh, for cripes' sake. All units, he's running.",
		"I'd hate to have to chase you in this weather.",
		"Dispatch, we've got a runner. East side. Uff da.",
	],
	"cop_arrest": [
		"Well, that's about it, friend. Hands behind your back.",
		"I'll make sure the cuffs aren't too cold.",
		"You have the right to remain silent. I'd use it.",
	],
	"cop_lost": [
		"Lost him. Don't tell the sergeant. Please.",
		"Well. That's different.",
	],
	"cop_witness": [
		"Folks, I'll need a statement. No rush. Well, some rush.",
		"Did anybody see which way they went? Anybody?",
	],
	# Mission dialogue (contextual, non-story)
	"mission_nudge_dale": [
		"You looking for the curd place? Down past the co-op, you bet.",
		"Oh, you're the delivery guy. Over there. Hurry before it gets cold.",
	],
	"mission_nudge_judy": [
		"If you're looking for the bank, it's the big brick one. Can't miss it.",
		"The garage? Oh, that's down by the creek. Careful of the ice.",
	],
	# ---- Banter (scripts/core/banter.gd). Append only. ----
	"aaron.crash": [
		"Ope! That mailbox came outta nowhere.",
		"Well, that's gonna buff right out.",
		"I meant to do that. Station promotion.",
		"Uff da. There goes the deductible.",
		"Sorry, Buick. Sorry, everybody.",
		"That's not a dent. That's character.",
		"That snowbank came at ME.",
		"My insurance guy just woke up screaming.",
	],
	"aaron.jump": [
		"Holy buckets, we're airborne!",
		"Put that on the morning show!",
		"My spine felt that one, folks.",
		"Ope, up we go! Ope, down we go!",
	],
	"aaron.drift": [
		"Ice driving. Learned it in a Fleet Farm lot.",
		"Sideways, just like my career!",
		"Steer into it. Steer into everything.",
	],
	"aaron.steal": [
		"I'm just borrowing it. Minnesota borrowing.",
		"They left the seat warmer on. That's an invitation.",
		"I'll bring it back with a full tank. Probably.",
		"Finders keepers. That's state law, I think.",
	],
	"aaron.hit": [
		"Ow! Right in the flannel!",
		"Hey! I'm a public figure!",
		"Corks sting worse in January.",
		"Uff da! Right in the ratings!",
	],
	"aaron.wanted_up": [
		"Uh oh. The fuzz wants a word.",
		"Now it's a whole thing.",
		"Sirens. My least favorite jingle.",
	],
	"aaron.wanted_lost": [
		"Lost 'em. Radio voice, ninja feet.",
		"And nobody saw nothin'. You betcha.",
	],
	"aaron.buy": [
		"Keep the change. Just kidding, gimme it.",
		"Tax deductible. It's research.",
		"That's the whole paycheck, then.",
		"Ooh. Receipt. I'll lose that immediately.",
	],
	"aaron.eat": [
		"Oh, that's real good. Real good.",
		"Just a little bite. The whole basket.",
		"Now that's a hotdish with some ambition.",
		"Squeaks like a happy little mouse.",
	],
	"aaron.fat": [
		"These pants have shrunk. That's the dryer.",
		"I'm not gaining. I'm insulating.",
		"Radio adds ten pounds. So did lunch.",
	],
	"aaron.stoneys": [
		"Stoney's! Smells like carpet and hope.",
		"Just one. Maybe one and a jukebox.",
	],
	"aaron.bankvisit": [
		"Just a normal bank visit. Totally normal.",
		"Look how shiny their floor is.",
	],
	"aaron.house": [
		"Boots off. I'm not an animal.",
		"Anybody home? I let myself in, politely.",
		"Oh, they got the nice soap.",
	],
	"aaron.snow": [
		"Who needs a plow? I got shins.",
		"Right through the drift. Beautiful.",
		"That pile had it coming.",
	],
	"aaron.jukebox": [
		"Oh, this is my song. Don't talk.",
		"Frankie, you magnificent son of a gun.",
	],
	"aaron.idle": [
		"Could stand here all day. Might have to.",
		"I wonder if anybody's listening to the station.",
		"My toes quit on me an hour ago.",
		"Twenty below and I wore the thin socks.",
		"This is what we call dead air, folks.",
		"Should've brought a hotdish.",
	],
	"oz.crash": [
		"Oh geez! My whole life flashed. Mostly snacks.",
		"I'd like to get out and walk now.",
		"Was that the mailman? Please say yes.",
		"I'm okay! Are you okay? Are snacks okay?",
	],
	"oz.bail": [
		"What the hell are you doing?!",
		"What the hell are you doing? We were going someplace!",
		"The door's for when it's stopped, bud!",
	],
	"oz.windshield": [
		"What the hell are you doing out there?!",
		"You went through the window! People don't do that!",
	],
	"oz.down": [
		"Get up, bud. Please get up.",
	],
	"oz.jump": [
		"My ears are flying! Look at my ears!",
		"Again! No. Wait. Yes, again!",
	],
	"oz.drift": [
		"Slidey! I don't care for slidey.",
	],
	"oz.steal": [
		"New car smell! Somebody else's, but still.",
	],
	"oz.hit": [
		"Hey! Quit it! That's my guy!",
	],
	"oz.wanted": [
		"The loud cars are coming. I didn't do it.",
	],
	"oz.lost": [
		"We're good dogs again, then.",
	],
	"oz.food": [
		"You gonna finish that? Asking for me.",
	],
	"oz.ride": [
		"Are we there yet? Where's there?",
		"Crack the window. I got sniffin' to do.",
		"I'd drive, but I got no thumbs.",
		"This is the best day. Since yesterday.",
		"You missed a squirrel. Go back.",
		"This seat warmer and me are in love.",
	],
	"oz.door": [
		"New floor! Smells like old mittens.",
		"Wipe your paws. I never do.",
	],
	"oz.snow": [
		"Snow! I'm gonna put my whole face in it.",
		"Some of this snow is yellow. Not mine. Some.",
	],
	"oz.idle": [
		"We just standin'? I'm good at this.",
		"Ya know, my belly's right here. Unrubbed.",
		"I smelled a thing. Big news. Huge.",
	],
	"ped_m.car2": [
		"Geez, is that a car or a rumor?",
		"You park like my brother-in-law.",
		"Heard ya comin' from two counties over.",
	],
	"ped_m.gun2": [
		"That's a lotta hardware for a Tuesday.",
	],
	"ped_m.big": [
		"Somebody's been to the fish fry. Weekly.",
	],
	"ped_m.oz": [
		"Now that's a good-lookin' dog, there.",
		"Does he bite? Or just talk?",
	],
	"ped_f.car2": [
		"Nice wheels, hon. Signal next time.",
	],
	"ped_f.gun2": [
		"Is that loaded? Are you? Be careful.",
	],
	"ped_f.big": [
		"You look healthy! That's a compliment here.",
		"Somebody's ready for winter!",
	],
	"ped_f.oz": [
		"Oh, who's a good boy? Not you, Aaron.",
		"Look at that sweet face. I'd take him home.",
	],
	"clerk.loiter": [
		"Take your time, hon. I got till spring.",
		"You gonna buy somethin' or just thaw?",
		"Fresh batch. I'm not sayin' anything else.",
		"That jacket's drippin' on my floor, there.",
	],
	"cheeto.loiter": [
		"You look like a fella with a story. I got till close.",
		"Peanuts are free. The bowl ain't.",
		"Jukebox takes quarters. Not Canadian ones. Tell Digger.",
	],
	"cop.heat_low": [
		"Sir, could ya pull over when it's handy?",
		"It's just a warning. So far.",
		"I got paperwork. Don't make it two pages.",
		"Excuse me! Hi! Police! Hello?",
	],
	"cop.heat_mid": [
		"Okay, now I'm gettin' a little upset!",
		"Knock it off! My coffee's gettin' cold!",
		"Backup! And somebody bring bars!",
	],
	"cop.heat_high": [
		"The whole county's here! Even Gary!",
		"This is way past a stern talking-to!",
		"My shift ended an hour ago! Stop!",
		"Somebody call my wife, I'm gonna be late!",
	],
	"digger.visit": [
		"Make yourself at home, eh. I did, back in March.",
		"Johnny calls this a visit. I get mail here now.",
		"He leaves the porch light on for me. Never says a word.",
		"I fed your dog. He said you never do.",
	],
}

## Which voice directory a non-dotted category belongs to: assets/audio/voices/<voice>/<id>.<ext>.
## Placeholder voice ids and personalities live in tools/voice_map.json.
const CAT_VOICE := {
	"oz.bump": "oz",
	"bump_dale": "mn_dale", "bump_apology_dale": "mn_dale", "bump_irritated_dale": "mn_dale",
	"bump_harass_dale_1": "mn_dale", "bump_harass_dale_2": "mn_dale", "bump_harass_dale_3": "mn_dale",
	"bump_threat_dale": "mn_dale", "carjack_driver_dale": "mn_dale", "mission_nudge_dale": "mn_dale",
	"bump_judy": "mn_judy", "bump_apology_judy": "mn_judy", "bump_irritated_judy": "mn_judy",
	"bump_harass_judy_1": "mn_judy", "bump_harass_judy_2": "mn_judy", "bump_harass_judy_3": "mn_judy",
	"bump_threat_judy": "mn_judy", "carjack_driver_judy": "mn_judy", "mission_nudge_judy": "mn_judy",
	"bump_kyle": "mn_kyle", "carjack_witness": "mn_kyle",
	"ambient_pair_snow_a": "mn_dale", "ambient_pair_snow_b": "mn_arlene",
	"ambient_pair_parking_a": "mn_kyle", "ambient_pair_parking_b": "mn_dale",
	"ambient_pair_hotdish_a": "mn_arlene", "ambient_pair_hotdish_b": "mn_judy",
	"ambient_pair_lake_a": "mn_dale", "ambient_pair_lake_b": "mn_arlene",
	"bank_teller_greet": "mn_marge", "bank_teller_robbed": "mn_marge",
	"bank_teller_alarm": "mn_marge", "bank_teller_after": "mn_marge",
	"bank_guard_challenge": "mn_gary", "bank_guard_hurt": "mn_gary", "bank_guard_flee": "mn_gary",
	"bank_manager_panic": "mn_lowell", "bank_manager_after": "mn_lowell",
	"bank_civ_panic": "mn_arlene", "bank_civ_after": "mn_dale",
	"cop_warn": "mn_nygaard", "cop_pursuit": "mn_nygaard", "cop_arrest": "mn_nygaard",
	"cop_lost": "mn_nygaard", "cop_witness": "mn_nygaard",
}

## Conversation pairs: name -> {a, b} categories; played a0,b0,a1,b1,...
const PAIRS := {
	"snow": {"a": "ambient_pair_snow_a", "b": "ambient_pair_snow_b"},
	"parking": {"a": "ambient_pair_parking_a", "b": "ambient_pair_parking_b"},
	"hotdish": {"a": "ambient_pair_hotdish_a", "b": "ambient_pair_hotdish_b"},
	"lake": {"a": "ambient_pair_lake_a", "b": "ambient_pair_lake_b"},
}


## Ordered [category, index] steps for a pair conversation.
static func pair_steps(pair: String) -> Array:
	var out := []
	var p: Dictionary = PAIRS.get(pair, {})
	if p.is_empty():
		return out
	var n := mini((BANK[p["a"]] as Array).size(), (BANK[p["b"]] as Array).size())
	for i in n:
		out.append([p["a"], i])
		out.append([p["b"], i])
	return out


## Voice directory for a category ("" if unvoiced legacy generic category).
static func voice_dir_for_category(category: String) -> String:
	if CAT_VOICE.has(category):
		return CAT_VOICE[category]
	return category.get_slice(".", 0) if category.contains(".") else ""


## A random line for a category as {"id", "text"}; stable per-index IDs, never empty.
static func pick(category: String, rng: RandomNumberGenerator = null) -> Dictionary:
	var lines: Array = BANK.get(category, [])
	if lines.is_empty():
		return {"id": "", "text": ""}
	var i := (rng.randi() if rng != null else randi()) % lines.size()
	return {"id": id_for(category, i), "text": str(lines[i])}


## Stable ID: "npc.<cat>.<n>" for legacy categories, "<cat>.<n>" for dotted character categories.
static func id_for(category: String, i: int) -> String:
	return "%s.%d" % [category, i] if (category.contains(".") or CAT_VOICE.has(category)) else "npc.%s.%d" % [category, i]


## Voice clip for an ID, or null when the line is subtitle-only. The ID prefix names the
## character directory under assets/audio/voices; the manifest links ID, text and clip.
static func voice(id: String) -> AudioStream:
	var dir := voice_dir_for_id(id)
	if dir == "":
		return null
	for ext in ["res", "ogg", "mp3"]:
		var path := "res://assets/audio/voices/%s/%s.%s" % [dir, id, ext]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


## Voice directory for a line ID ("" for legacy generic "npc.*" lines).
static func voice_dir_for_id(id: String) -> String:
	if id.begins_with("npc."):
		return ""
	var cat := id.substr(0, id.rfind("."))
	return voice_dir_for_category(cat)


## (category, index, text) for an ID, or {} if unknown.
static func lookup(id: String) -> Dictionary:
	var cut := id.rfind(".")
	if cut < 0:
		return {}
	var cat := id.substr(0, cut)
	if id.begins_with("npc."):
		cat = id.substr(4, cut - 4)
	if not BANK.has(cat):
		return {}
	var i := int(id.substr(cut + 1))
	if i < 0 or i >= (BANK[cat] as Array).size():
		return {}
	return {"category": cat, "index": i, "text": BANK[cat][i]}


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
