#!/usr/bin/env python3
"""Apply Oz's Minnesotan rewrite (offline). Run ONLY right before voice_build.py --execute with a key
that has at least 1500 characters of quota; otherwise the old Oz recordings stop matching."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = ["scripts/core/mission_data.gd", "scripts/core/npc_lines.gd", "scripts/actors/dog_companion.gd",
         "scripts/game.gd", "assets/audio/voices/oz/manifest.json"]
LINES = {
    "Three hundred? How many walks is that?": "Three hundred? Oh, geez. How many walks is that, then?",
    "I was reading the snow.": "Oh, I was just reading the snow there.",
    "I learned from the best.": "Well, I learned from the best, didn't I.",
    "Good boy? I want a cut.": "Good boy, huh? I'd take a cut, though.",
    "I take payment in cheese curds.": "I take payment in cheese curds, then.",
    "Fine. I'll guard this exact spot.": "Fine. I'll just guard this exact spot here.",
    "You had me at walk.": "Ope. You had me at walk.",
    "Shotgun. And crack the window.": "Shotgun. And crack the window a smidge, would ya.",
    "He's asking me to lie.": "Oh, now he's asking me to lie.",
    "That was me. I'm excited.": "Ope, that was me. I'm excited.",
    "Try your indoor voice.": "Maybe try your indoor voice, there.",
    "One without a podcast.": "One without a podcast, ideally. Yah.",
    "Somebody left fries. I'm on it.": "Somebody left fries. Uff da. I'm on it.",
    "Please say we're taking the bridge.": "Please tell me we're takin' the bridge, then.",
    "Highway 23. Window down. Yes.": "Oh, Highway 23. Window down. Yah, sure.",
    "I smelled curds. Back to St. Cloud?": "I smelled curds. Back to St. Cloud then, or what?",
    "I'd like it noted that I stayed out of that.": "I'd like it noted that I stayed out of that, there.",
    "We could just say it was the ice.": "We could just say it was the ice, then.",
    "Whole new county. So many new smells.": "Whole new county. Oh, so many new smells.",
    "A bar with a dog-friendly floor. I approve.": "A bar with a dog-friendly floor. Oh, that's real nice.",
}


def apply(reverse=False):
    for name in FILES:
        path = ROOT / name
        text = path.read_text()
        for old, new in LINES.items():
            a, b = (new, old) if reverse else (old, new)
            text = text.replace(json.dumps(a), json.dumps(b))
        path.write_text(text)


if __name__ == "__main__":
    import sys
    apply("--revert" in sys.argv)
