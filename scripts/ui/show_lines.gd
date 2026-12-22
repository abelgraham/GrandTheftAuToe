extends RefCounted
## Writing for the live show. BEATS are keyed by the soundboard button that fits:
## 0 airhorn (big news), 1 rimshot (a joke), 2 crickets (a dud), 3 sad trombone (a small tragedy).

const BEATS := [
	[
		"Big news: the Coborn's has a second rotisserie chicken.", "Caller: 'I got the driveway done before the plow came back!'",
		"Breaking: the Sauk River is officially open for tubes. In May.", "Caller: 'Forty-one years sober from decaf.'",
		"Johnny found a parking spot downtown. A legal one.", "Caller: 'My walleye was big enough to need a second guy.'",
		"Folks, the McRib is back in Waite Park.", "Caller: 'I passed my road test! Fifth time!'",
		"We have a new sponsor. They pay in actual money.", "Caller: 'The pothole on Division has been FILLED.'",
		"St. Cloud wins Most Parking Lot, three years running.", "Caller: 'My kid moved out and took the drum set.'",
		"The furnace guy showed up inside the window he gave us.", "Caller: 'Meat raffle. I won both pork loins.'",
		"Station update: the good microphone works.", "Caller: 'It got above zero and I wore shorts to celebrate.'",
	],
	[
		"I'd tell you an ice fishing joke, but it'd go over your heads. Or through.", "My doctor said cut back on cheese curds. So now I slice them.",
		"Caller: 'I'm reading a book on anti-gravity.' Sir, you called about tires.", "The Vikings' trophy case is the cleanest room in the state.",
		"I asked the plow driver for directions. He said follow him. I'm in Fargo.", "Johnny's chair squeaks in B flat. It's the only thing here on key.",
		"Minnesota has two seasons: winter and road construction about winter.", "My snowblower started first pull. I didn't recognize it. Called the cops.",
		"Sartell and Sauk Rapids walk into a bar. Waite Park says they're full.", "I'm not saying the coffee's weak. It asked me for help.",
		"Uff da is Norwegian for 'I lifted it wrong.'", "Caller: 'My wife says I never listen.' Great, sir, what's your question?",
		"The HOA banned my lawn walleye. Said it was out of scale.", "I've been on a diet for two weeks and all I lost was fourteen days.",
		"We asked a moose for comment. He was unavailable and also a moose.", "I'm a morning person. The person is mad, but it is morning.",
	],
	[
		"So anyway, I've been thinking about gutters.", "Caller: 'Longtime listener. ...That's it. That's the call.'",
		"Here's a fun fact about road salt. Just the one. It's salt.", "Johnny: 'You had to be there.' We were. It wasn't.",
		"Caller: 'Get it? Because of the thing? From yesterday?'", "I'm going to try my impression of a humidifier.",
		"My nephew made a podcast and I'd like to read all of episode one.", "Caller: 'I also have a mailbox.' And?",
		"Knock knock. No, I forgot the rest.", "This next bit is about my fantasy curling team.",
		"Caller: 'I'll wait while you guess what I had for lunch.'", "I practiced that one in the truck and it killed. In the truck.",
		"Let's go over last month's water bill, line by line.", "Caller: 'Sorry, I had you on speaker with nobody.'",
		"Puns about lutefisk. I have nine. Here's the worst.", "Johnny laughs politely, alone, at his own remark.",
	],
	[
		"Caller: 'I dropped my whole hotdish on the church steps.'", "The Vikings had a lead. Had.",
		"Caller: 'My fish house went through. Just the house. I'm okay.'", "I left a case of pop in the truck overnight. All of it. Gone.",
		"Caller: 'I waved back at a guy who wasn't waving at me.'", "Our bumper stickers arrived. They say STEEL TOW.",
		"Caller: 'The dog ate the raffle ticket. The winning one.'", "My block heater cord. I drove off with it still in the wall.",
		"Caller: 'I shoveled the neighbor's driveway by mistake. All of it.'", "The bakery was out of caramel rolls by 6:02.",
		"Caller: 'My ex got the good ice auger.'", "Johnny's soup has been in the microwave since Friday.",
		"Caller: 'I said you too to the dentist when he said open wide.'", "The last lefse tore. Right down the middle.",
		"Caller: 'They discontinued my pants.'", "I waxed the car. It is now sleeting.",
	],
]

# Callers about to say something that costs money. Dump them.
const DUMPS := [
	"'Okay, so my boss's gate code, and write this down, is four, seven...'", "'I'm gonna spoil the whole season finale. So the sheriff was actually...'",
	"'My neighbor's full legal name and why I hate his fence is...'", "'Now I've never said this word on the radio before, but...'",
	"'Here's the secret recipe Aunt Bev made me swear never to...'", "'I'd like to sing the entire song, the one that costs money to...'",
	"'What I REALLY think of the Lutheran ladies' bars is that they're...'", "'The surprise party for Deb is Saturday at...'",
	"'This mattress store downtown, and I have zero proof, is run by...'", "'My cousin's bank PIN is easy to remember because it's...'",
	"'Kids, if you're listening, the truth about the tooth fairy is...'", "'Oh, you want to know what that ref can go and...'",
	"'My wife doesn't know I bought a second boat. It's parked at...'", "'I'm about to give out the county commissioner's home phone. Six, one...'",
]

# These sound bad and are fine. Let them finish.
const DECOYS := [
	"'I'll tell the mayor exactly where he can stick... his raffle entry. In the box.'", "'This is gonna get me in trouble, but... I like the new roundabout.'",
	"'What the HECK is the deal with... how nice it was Tuesday.'", "'I want to say something about your mother... she makes a lovely bar.'",
	"'Pardon my language, but... gosh.'", "'I'm naming names: Gary, Gary, and Gary. Great plow crew.'",
	"'You won't BELIEVE what my neighbor did... returned my ladder.'", "'I've had it up to HERE with... this snowbank. It's quite tall.'",
]

# [name, pitch, tier]  tier 0 steady, 1 lively, 2 loose cannon
const CALLERS := [
	["Deb, Sartell", "wants to discuss her bird feeder", 0], ["Arne, Cold Spring", "parked, has nowhere to be", 0],
	["Marlys, Rice", "has a hotdish update", 0], ["Gordy, St. Joe", "reads you the temperature", 0],
	["Pastor Ted", "bake sale, but make it quick", 0], ["Tyler, Waite Park", "says 'so this is wild'", 1],
	["Kayla, Sauk Rapids", "her dad is on the roof", 1], ["Big Mike", "lost an argument with a goose", 1],
	["Shirley, 84", "has been drinking coffee since 3", 1], ["Night-shift Pete", "hasn't slept, has theories", 1],
	["UNKNOWN NUMBER", "heavy wind, some yelling", 2], ["Randy, 'from the lake'", "it is 7 a.m. and he's cheerful", 2],
	["Deer Stand Doug", "whispering. why is he whispering", 2], ["Bachelorette van", "all of them, at once", 2],
	["Your landlord", "wants to be 'on the program'", 2],
]

# [opening, middle, chat tell, ending]
const JOHNNY_GOOD := [
	["So I'm at the DMV and the guy ahead of me has a fish.", "Not a photo. A fish. In his arms.", "chat: OH. keep going", "And they gave it a number. B-12."],
	["My chair guy came over. There's no such thing as a chair guy.", "So who did I give a sandwich to?", "chat: i need to know", "Mailman. Excellent with chairs."],
	["I got a cease and desist from a walleye.", "His lawyer, technically.", "chat: lmao go on", "Also a walleye."],
	["You ever see a man parallel park a snowmobile?", "I have. Outside the courthouse.", "chat: this is the good stuff", "Judge gave him a nine."],
	["Remember my Uncle Lars and the canoe?", "They found it. On the roof of the Perkins.", "chat: NO WAY", "Lars says it's where he left it."],
	["I went to the meat raffle with one dollar.", "I left with a freezer.", "chat: how. HOW", "Nothing in it. Still counts."],
]
const JOHNNY_BAD := [
	["Let me tell you about my gutters.", "So there's your downspout, and then your elbow.", "chat: oh no. part two", "And the elbow comes in two sizes."],
	["I had a dream last night.", "You were in it, but you weren't you.", "chat: switching to farm report", "Then it was my school. But it was a Kwik Trip."],
	["People don't talk about printer toner.", "I'm going to.", "chat: please. no", "Cyan is a sort of blue."],
	["My fantasy curling team.", "First pick. Now this was back in October.", "chat: my battery is dying and i'm glad", "Second pick. Also October."],
	["I've been reading the warranty on this chair.", "Section four, subsection B.", "chat: is the stream frozen", "Casters are excluded."],
	["So the thing about daylight saving.", "And I'm not taking a side.", "chat: brb forever", "Both sides have clocks."],
]

# Reused word for word from Johnny's recorded lines.
const SIGN_OFF := {
	"S": ["Three hundred. Exactly. I'm... genuinely impressed.", "That one I'd have paid for. Not me. Somebody."],
	"A": ["See, that's why I roll in here.", "That one I'd have paid for. Not me. Somebody."],
	"B": ["That's a solid B-minus of a bit.", "Keep going, the meter's not dead."],
	"C": ["You deal in unemployment. Go get the money.", "My chair squeaked and that got a bigger reaction.", "I've heard worse. From you. Tuesday."],
}
