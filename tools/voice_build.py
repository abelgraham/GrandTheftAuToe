#!/usr/bin/env python3
"""Dev only. Inventory every spoken line, generate the missing clips, pack them and write manifests.

  python3 -B tools/voice_build.py                       # offline: coverage and character estimate
  ELEVENLABS_KEY_FILE=~/keyfile python3 -B tools/voice_build.py --execute

Clips already matching their request fingerprint are kept. Responses are cached (same scheme as
aaron_voice.py), so identical text+voice is never billed twice. Aaron and Johnny voice ids are
read from their manifests and never changed."""
import argparse, json, os, re, shutil, subprocess, tempfile
from pathlib import Path
import voice_api as api
import voice_manifest as vm
from aaron_voice import FORMAT, atomic, digest, speech_text

ROOT = vm.ROOT
VOICES = ROOT / "assets/audio/voices"
MODEL = "eleven_multilingual_v2"
LOCKED = {"aaron", "johnny"}
# Premade voices (voice design is not permitted for the current key). Existing casts keep theirs.
CAST = {
    "oz": "kCsSdctxeSyWoN8e3Mmw",  # the account's generated "Oz", described "More American, Minnesota"
    "mn_dale": "iP95p4xoKVk53GoZ742B", "mn_judy": "EXAVITQu4vr4xnSDxMaL", "mn_kyle": "TX3LPaxmHKxFdv7VOQHJ",
    "mn_arlene": "SAz9YHcvj6GT2YYXdXww", "mn_marge": "hpp4J3VqNfWAUOO0d1Us", "mn_gary": "nPczCjzI2devNBz1zQrb",
    "mn_lowell": "pNInz6obpgDQGcFmaJgB", "mn_nygaard": "cjVigY5qzO86Huf0OWal", "cop": "cjVigY5qzO86Huf0OWal",
    "bartender": "FGY2WhTYpPnrIDTdsKH5", "patron": "N2lVS1w4EtoT3dr4eOWO", "vendor": "CwhRBWXzGAHq8TQ4Fs17",
    "cheeto": "pqHfZKP75CvOlQylNhV4", "doris": "XrExE9yKIg1WjnnlVkGX", "ped_m": "bIHbv24MWmeRgasZH58o",
    "ped_f": "cgSgspJ2msm6clMCkdW9", "digger": "FGY2WhTYpPnrIDTdsKH5",
}
# directory that borrows another character's casting
ALIAS = {"brenda": "mn_marge", "kayla": "ped_f", "gordy": "cheeto", "randy": "mn_gary",
         "halvorsen": "mn_lowell", "customer": "mn_arlene", "clerk": "mn_judy", "clerk_guns": "mn_gary"}
# Generic categories -> every directory whose character can show that line.
PED = ["ped_m", "ped_f", "mn_dale", "mn_marge", "mn_arlene"]
LEGACY = {
    "ped_gun": PED, "ped_hit": PED + ["mn_kyle", "doris", "johnny"], "ped_bump": PED + ["mn_kyle", "doris", "johnny"],
    "carjack_victim": ["ped_m"],
    "clerk_greet_food": ["clerk"], "clerk_greet_guns": ["clerk_guns"], "clerk_thanks": ["clerk"],
    "clerk_poor": ["clerk"], "clerk_robbed": ["clerk"],
    "clerk_weight_1": ["clerk", "doris"], "clerk_weight_2": ["clerk", "doris"], "clerk_weight_3": ["clerk", "doris"],
    "cop_chase": ["cop"], "cop_stolen_car": ["cop"], "bystander_idle": ["mn_dale"], "bystander_alarm": ["mn_arlene"],
    "doris_chat": ["doris"],
}
SPEAKER_DIR = {"Aaron": "aaron", "Johnny": "johnny", "Oz": "oz", "Doris": "doris", "Vendor": "vendor",
               "Cheeto": "cheeto", "Cop": "cop"}
STR = r'"((?:[^"\\]|\\.)*)"'


def read(p):
    return (ROOT / p).read_text()


def slug(text):
    return "script." + re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")[:40] + "." + digest(text.encode())[:6]


def inventory():
    """[(dir, id, text)] for every line of dialogue the game shows as text."""
    out = []
    src = read("scripts/core/npc_lines.gd")
    bank = vm.parse_bank(src)
    cat_voice = dict(re.findall(r'"([^"]+)":\s*"([^"]+)"', vm.block(src, "CAT_VOICE")))
    for cat, texts in bank.items():
        dotted = "." in cat or cat in cat_voice
        for i, t in enumerate(texts):
            lid = ("%s.%d" if dotted else "npc.%s.%d") % (cat, i)
            if dotted:
                out.append((cat_voice.get(cat) or cat.split(".")[0], lid, t))
            else:
                out += [(d, lid, t) for d in LEGACY[cat]]

    def add(d, t):
        out.append((d, slug(t), t))

    cfg = read("scripts/core/game_config.gd")
    quick = re.search(r"const QUICK_CONTRIBUTION\s*:?=\s*(\d+)", cfg).group(1)
    reward = re.search(r"const REWARD\s*:?=\s*(\d+)", read("scripts/world/favors.gd")).group(1)
    for f in ("scripts/core/mission_data.gd", "scripts/game.gd"):
        for who, t in re.findall(r'\[\s*"(Aaron|Johnny|Oz|Doris|Vendor)",\s*' + STR, read(f)):
            add(SPEAKER_DIR[who], json.loads(f'"{t}"').replace("%d", quick))
    game = read("scripts/game.gd")
    for t in re.findall(r'show_subtitle\("Vendor", ' + STR + r' if north else ' + STR, game)[0]:
        add("vendor", t)
    for who, t in re.findall(r'say_if_quiet\("(\w+)", ' + STR, game):
        add(SPEAKER_DIR[who], t)
    for t in re.findall(r'_comment\(' + STR, read("scripts/actors/dog_companion.gd")):
        add("oz", t)
    favors = read("scripts/world/favors.gd")
    for t in re.findall(r'(?:menu\.open\("Doris", |line = )' + STR, favors):
        add("doris", t.replace("%d", reward))
    robbery = read("scripts/world/robbery.gd")
    block = vm.block(robbery, "LINES")
    for kind, body in re.findall(r'"(\w+)":\s*\[(.*?)\],?\n', block, re.S):
        for t in re.findall(STR, body):
            add("clerk_guns" if kind == "guns" else "clerk", t)
    # lines spoken in the open world that the first pass never queued (last, so they are recorded after the rest)
    npc = read("scripts/actors/interior_npc.gd")
    for t in re.findall(STR, re.search(r"const DIGGER_LINES := \[(.*?)\]", npc, re.S).group(1)):
        add("digger", t)
    social = read("scripts/actors/ped_social.gd")
    rooms = read("scripts/world/interiors.gd")
    chatter = []
    for name in ("SHOVED", "REACT_LINES", "CHAT", "REPLY"):
        m = re.search(r"const %s := \{(.*?)\n\}" % name, social, re.S)
        if m:
            chatter += [t for t in re.findall(STR, m.group(1)) if " " in t]
    for name in ("LINES",):
        m = re.search(r"const %s := \{(.*?)\n\}" % name, rooms, re.S)
        chatter += [t for t in re.findall(STR, m.group(1)) if " " in t]
    chatter += re.findall(STR, re.search(r"const SCARED := \[(.*?)\]", rooms, re.S).group(1))
    done = set()
    for t in chatter:
        t = json.loads(f'"{t}"')
        if t not in done and "%" not in t:
            add("ped_m" if len(done) % 2 == 0 else "ped_f", t)
            done.add(t)
    seen, uniq = set(), []
    for d, lid, t in out:
        if (d, t) not in seen or not lid.startswith("script."):
            if lid.startswith("script.") and any(x[0] == d and x[2] == t for x in uniq):
                continue
            seen.add((d, t))
            uniq.append((d, lid, t))
    return uniq


def config_for(d):
    path = VOICES / d / "manifest.json"
    if path.exists():
        cfg = json.loads(path.read_text())
    else:
        cfg = {"character": d, "voice_id": "", "model_id": MODEL, "test_id": "", "lines": []}
    if d not in LOCKED:
        cfg["voice_id"] = CAST[ALIAS.get(d, d)]
    return cfg


def plan():
    """Merge the inventory into the manifests (in memory). Returns configs and the lines to build."""
    configs, todo = {}, []
    for d, lid, text in inventory():
        cfg = configs.setdefault(d, config_for(d))
        rows = cfg["lines"]
        row = next((r for r in rows if r["id"] == lid), None)
        # story manifests use their own ids: match by text first
        if row is None:
            row = next((r for r in rows if r["text"] == text and (d in LOCKED or d == "oz" or lid.startswith("script."))), None)
        if row is None:
            row = {"id": lid, "text": text, "audio": f"res://assets/audio/voices/{d}/{lid}.res"}
            rows.append(row)
        row["text"] = text
        body = {"model_id": MODEL, "text": speech_text(row)}
        fp = digest(json.dumps([cfg["voice_id"], FORMAT, body], sort_keys=True).encode())
        target = ROOT / row["audio"].removeprefix("res://")
        if not (row.get("request_sha256") == fp and target.exists() and row.get("audio_sha256") == digest(target.read_bytes())):
            todo.append((d, row, cfg["voice_id"], body, fp, target))
    for cfg in configs.values():
        if not cfg["test_id"]:
            cfg["test_id"] = cfg["lines"][0]["id"]
    return configs, todo


def godot():
    g = os.getenv("GODOT_BIN") or shutil.which("godot")
    return g or str(next((Path.home() / ".var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions").glob("Godot_v4_8-*/Godot*.x86_64")))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--execute", action="store_true")
    a = ap.parse_args()
    configs, todo = plan()
    total = sum(len(c["lines"]) for c in configs.values())
    need = {t[4]: len(t[3]["text"]) for t in todo if not (api.CACHE / (t[4] + ".mp3")).exists()}
    print(f"{total} manifest lines, {len(todo)} to build, {sum(need.values())} new characters", flush=True)
    if not a.execute:
        return
    api.CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    stopped = ""
    with tempfile.TemporaryDirectory() as tmp:
        jobs = []
        for n, (d, row, voice, body, fp, target) in enumerate(todo):
            cache = api.CACHE / (fp + ".mp3")
            if not cache.exists():
                if stopped:
                    continue
                size = len(body["text"])
                api.charge(size)
                try:
                    data = api.call(f"/v1/text-to-speech/{voice}?output_format={FORMAT}", body)
                except api.ApiError as e:
                    api.refund(size)
                    stopped = str(e)
                    print("generation stopped:", d, row["id"], e, flush=True)
                    continue
                atomic(cache, data)
            if d in LOCKED:
                src = cache
            else:
                src = Path(tmp) / f"{n}.{'wav' if d == 'oz' else 'mp3'}"
                enc = ["-ar", "16000", "-c:a", "pcm_s16le"] if d == "oz" else ["-ar", "22050", "-b:a", "32k"]
                subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", cache, "-af", "loudnorm=I=-18:TP=-2:LRA=8",
                                "-ac", "1", *enc, src], check=True)
            target.parent.mkdir(parents=True, exist_ok=True)
            jobs.append({"src": str(src), "out": row["audio"], "id": row["id"], "text": row["text"], "n": n})
        jobfile = Path(tmp) / "jobs.json"
        jobfile.write_text(json.dumps(jobs))
        env = {k: v for k, v in os.environ.items() if not k.startswith("ELEVENLABS")}
        env["XDG_DATA_HOME"] = tmp
        r = subprocess.run([godot(), "--headless", "--path", str(ROOT), "-s", "tools/voice_pack.gd", "--", str(jobfile)],
                           env=env, capture_output=True, text=True, timeout=300)
        print(r.stdout.strip()[-500:], r.stderr.strip()[-800:])
        if r.returncode:
            raise SystemExit("packing failed")
        for j in jobs:
            d, row, voice, body, fp, target = todo[j["n"]]
            row.update(request_sha256=fp, audio_sha256=digest(target.read_bytes()))
            if d == "oz":
                row["mix"] = "speech-18"
    for d, cfg in configs.items():
        (VOICES / d).mkdir(exist_ok=True)
        # only rows that have a clip are published; the rest stay subtitle-only
        cfg["lines"] = [r for r in cfg["lines"] if (ROOT / r["audio"].removeprefix("res://")).exists()]
        atomic(VOICES / d / "manifest.json", (json.dumps(cfg, indent=2) + "\n").encode())
    print("characters billed so far:", api.spent(), "STOPPED: " + stopped if stopped else "")


if __name__ == "__main__":
    main()
