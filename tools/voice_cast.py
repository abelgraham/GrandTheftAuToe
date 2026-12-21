#!/usr/bin/env python3
"""Design the Minnesotan cast with ElevenLabs voice design (explicit, dev only). Writes voice ids
to tools/voice_map.json. Re-running reuses voices already in the account; nothing is deleted.
  ELEVENLABS_KEY_FILE=~/keyfile python3 -B tools/voice_cast.py
"""
import json
from pathlib import Path
import voice_api as api

MAP = Path(__file__).resolve().parent / "voice_map.json"
ACCENT = (" Speaks with a natural central Minnesota, Upper Midwest accent like the small-town folks in the film Fargo:"
          " rounded long O vowels, flat friendly A, gentle sing-song rhythm, unhurried, dry and understated. Not a caricature."
          " Clean studio recording.")
CAST = {
    "oz": ("A small dog who talks: a slightly nasal, compact, mid-pitched male voice, dry, deadpan and completely unbothered, with very strong Minnesota long O and A vowels.",
           "Oh, so we're goin' over the bridge then. Okay. I was readin' the snow over there, but sure. No, that's fine. I don't mind a bit."),
    "mn_dale": ("A man in his sixties, warm low gravelly voice, mild and understated.",
                "Ope, sorry there, didn't see ya. Well, that's different. They say we're gonna get some snow tonight, so you go ahead."),
    "mn_judy": ("A woman around fifty, bright and polite with a little steel under the niceness.",
                "Oh, I'm fine, I'm fine. You're fine? Good. No, you go first, really. I insist. There's hotdish on the counter if you're hungry."),
    "mn_kyle": ("A young man in his early twenties, soft, mumbly, apologetic and a bit nervous.",
                "Ope, my bad, dude. Sorry, sorry, I wasn't lookin'. You good? Yeah, you're good. I'll just, uh, wait over here then."),
    "mn_arlene": ("A woman in her seventies, thin lively voice, a church-basement gossip.",
                "Did you see how he parked that thing? I'm just sayin'. Two whole spots. Don't tell Karen I said anything about it, now."),
    "mn_marge": ("A woman in her forties, a bank teller, soft, cheerful and calm to a fault.",
                "Welcome in, be right with ya. Just fill out the slip there, hon. Oh my. Well. Okay then, I'll go ahead and get the drawer."),
    "mn_gary": ("A heavyset man near sixty, a bank security guard, husky, slow and good-natured.",
                "Hold on there, friend, real quick. Now let's not do anything silly. I'm two years from retirement, and I'd like to get there."),
    "mn_lowell": ("A man in his fifties, an office manager, higher reedy voice, over-calm and fussy.",
                "Everybody stay calm. I'm calm. We're all calm. I will be filing a report about this. Three reports, probably, in triplicate."),
    "mn_nygaard": ("A police officer in their late thirties, a woman with a steady medium-low voice, patient, tired and polite.",
                "Now, let's all just take a minute here. I'm gonna ask you to put that down, please. It's awful cold to be chasin' anybody."),
    "bartender": ("A woman in her fifties, a small-town bartender, smoky relaxed alto.",
                "What can I get ya? Pull up a stool. Water's free, so take two. I think maybe you've had enough there, hon."),
    "patron": ("A man in his forties, a bar regular and hockey fan, loud, jolly and a little tipsy.",
                "Hockey's on, don't talk to me. Oh, hey buddy! Somebody get this fella a hotdish. Skol! To the long winter, then."),
    "vendor": ("A man in his thirties, a food stall vendor, quick, hopeful, hungry tenor.",
                "Mornin'. Got a minute for a favor? I'm starving out here. Hotdish, and hot, that's all I ask. I'll make it worth your while."),
    "cheeto": ("A big jovial man in his fifties, a bar owner, booming hearty baritone.",
                "Welcome to Stoney's! Grab a stool, I'll be right with ya. First one's on the house. Kidding. Nothing's on the house, pal."),
    "doris": ("A very old woman around eighty, quavery, sweet and sharp-tongued.",
                "Well hello, dear. Come closer, I can't see you. Did you eat today? You look thin. I knew your mother, she couldn't park either."),
    "ped_m": ("A man around thirty-five, an ordinary friendly neighbor, clear medium voice.",
                "Hey there, how's it goin'? Only ten below, practically shorts weather. Not too bad. Could be worse. Could be Wisconsin."),
    "ped_f": ("A woman around thirty, an ordinary friendly neighbor, clear light voice.",
                "Oh hi, hon! Cold enough for ya? Don't slip, it's glare ice out there. They say snow by Tuesday, but they always say that."),
}


def main():
    vmap = json.loads(MAP.read_text())
    have = {v["name"]: v["voice_id"] for v in json.loads(api.call("/v1/voices"))["voices"]}
    for role, (desc, text) in CAST.items():
        name = f"GTAT MN {role}"
        vid = have.get(name)
        if not vid:
            try:
                api.charge(len(text))
                try:
                    r = json.loads(api.call("/v1/text-to-voice/design", {"voice_description": desc + ACCENT,
                                   "text": text, "model_id": "eleven_multilingual_ttv_v2"}))
                except api.ApiError:
                    api.refund(len(text))
                    raise
                vid = json.loads(api.call("/v1/text-to-voice", {"voice_name": name,
                                 "voice_description": (desc + ACCENT)[:990],
                                 "generated_voice_id": r["previews"][0]["generated_voice_id"]}))["voice_id"]
            except api.ApiError as e:
                print(role, "FAILED", e, flush=True)
                api.fatal(e)
                continue
        vmap["voices"][role] = {"voice_id": vid, "authorized": True, "who": desc, "designed": True}
        MAP.write_text(json.dumps(vmap, indent=2) + "\n")
        print(role, "ok", vid, flush=True)
    print("characters spent so far:", api.spent())


if __name__ == "__main__":
    main()
