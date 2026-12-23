extends RefCounted
## Data for the live show: the stunt deck and every spoken line (recorded clips, matched by text).

## id -> [caption, risk 1..3]
const STUNTS := {
	"horn": ["AIRHORN", 1], "oz": ["OZ TRICK", 1], "caller": ["PHONE A CALLER", 1],
	"spin": ["JOHNNY SPINS", 2], "guitar": ["AIR GUITAR", 2], "confetti": ["CONFETTI CANNON", 2],
	"desk": ["DESK DANCE", 3], "hotdish": ["HOTDISH FACE", 3],
}
## What the caller says, on screen only. Short: it has to read in one glance.
const CALLERS := [
	"\"Is this the plow guy?\"",
	"\"There's a goose in my garage. That's all.\"",
	"\"Tell Linda I still got her Tupperware.\"",
	"\"I'm out on the ice right now. Is that bad?\"",
	"\"First time caller. Second time divorced.\"",
	"\"My husband thinks I'm at Cub Foods.\"",
	"\"Can you say happy birthday? It's me.\"",
	"\"Louder. Dad's dozing and he loves you.\"",
	"\"Just wanted to hear somebody. Okay, bye.\"",
]
const OPEN := ["Aaron", "Good morning, St. Cloud!"]
const CALL := {
	"horn": "Airhorn!", "oz": "Oz, hit 'em with a trick!", "spin": "Spin that chair, Johnny!", "caller": "Caller, you're on the air!",
	"desk": "I'm getting on the desk!", "hotdish": "Hotdish me. Right in the face.", "confetti": "Fire the cannon!", "guitar": "Air guitar solo!",
}
const WIN := [["Johnny", "That's radio, baby!"], ["Johnny", "The phones are melting!"], ["Oz", "Ope! Woof woof!"]]
const WIN_BY := {"oz": ["Oz", "Watch this one, there. Woof!"], "desk": ["Johnny", "Aaron. Get down from there."],
	"spin": ["Johnny", "Wheeeee! Oh, no. Wheeeee!"], "hotdish": ["Oz", "Hotdish on the floor? Mine."]}
const FAIL := [["Johnny", "F, C, C! Everybody hide!"], ["Aaron", "Ow! My everything!"], ["Oz", "Oh, geez. That's not good."],
	["Johnny", "I warned you. I did warn you."], ["Johnny", "Greedy! You got greedy!"]]
const MORE := ["Aaron", "Oh, one more. One more!"]
const CUT := ["Johnny", "Smart. Take the money."]
const BREAK := ["Aaron", "We'll be right back!"]
const END := ["Johnny", "Cash is cash. Pleasure doing business."]
