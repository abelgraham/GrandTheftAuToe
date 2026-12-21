#!/usr/bin/env python3
"""Explicit, budgeted, OFFLINE-STEP voice generation. NOT run automatically; the owner runs it.

  python3 tools/voice_generate.py --voices oz,mn_dale --budget-chars 3000            # dry run (default)
  ELEVENLABS_API_KEY=... python3 tools/voice_generate.py --voices oz --budget-chars 500 --execute

Safety:
 * key is read ONLY from env ELEVENLABS_API_KEY, never from files, args or output; never logged
 * default is --dry-run: no network, prints what would be generated
 * --budget-chars N is a hard cap on characters sent (required with --execute)
 * only voices with "authorized": true in tools/voice_map.json AND a real voice_id AND named in
   --voices are generated. aaron and johnny are refused unconditionally
 * lines already cached (assets/audio/voices/<voice>/<id>.res|ogg|mp3) are skipped
 * result saved as assets/audio/voices/<voice>/<id>.mp3 (Godot imports it; run --import after)
Key needs: text_to_speech scope (voice list / user_read NOT needed when voice_id is set).
"""
import argparse, json, os, sys, urllib.request, urllib.error
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import voice_manifest as vm  # offline parser

ROOT = vm.ROOT
HOST = "https://api.elevenlabs.io"
NEVER = {"aaron", "johnny"}
MODEL = "eleven_multilingual_v2"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--voices", required=True, help="comma list of voice dirs, e.g. oz,mn_dale")
    ap.add_argument("--budget-chars", type=int, default=0)
    ap.add_argument("--execute", action="store_true", help="really call the API (default: dry run)")
    ap.add_argument("--dry-run", action="store_true", help="default; kept for clarity")
    a = ap.parse_args()
    execute = a.execute and not a.dry_run
    vmap = json.loads((ROOT / "tools/voice_map.json").read_text())
    wanted = [v.strip() for v in a.voices.split(",") if v.strip()]
    for v in wanted:
        info = vmap["voices"].get(v)
        if v in NEVER or v in vmap.get("never_voice", []):
            sys.exit(f"refused: {v} must not be voiced or modified")
        if not info or not info.get("authorized"):
            sys.exit(f"refused: {v} is not marked authorized in tools/voice_map.json")
        if execute and (info["voice_id"] in ("TBD", "") or info["voice_id"].startswith("EXISTING")):
            sys.exit(f"refused: {v} has placeholder voice_id")
    key = os.environ.get("ELEVENLABS_API_KEY", "")
    if execute:
        if not key:
            sys.exit("ELEVENLABS_API_KEY not set")
        if a.budget_chars <= 0:
            sys.exit("--budget-chars N required with --execute")
    src = (ROOT / "scripts/core/npc_lines.gd").read_text()
    bank = vm.parse_bank(src)
    cat_voice = dict(__import__("re").findall(r'"([^"]+)":\s*"([^"]+)"', vm.block(src, "CAT_VOICE")))
    spent = made = 0
    for cat, texts in bank.items():
        voice = cat_voice.get(cat) or (cat.split(".")[0] if "." in cat else "")
        if voice not in wanted:
            continue
        dotted = "." in cat or cat in cat_voice
        for i, t in enumerate(texts):
            lid = ("%s.%d" if dotted else "npc.%s.%d") % (cat, i)
            d = ROOT / "assets/audio/voices" / voice
            if any((d / f"{lid}.{e}").exists() for e in vm.EXTS):
                continue
            text = vm.spoken(t)
            if a.budget_chars and spent + len(text) > a.budget_chars:
                print(f"budget reached at {spent} chars; stopping")
                print(f"{'generated' if execute else 'would generate'} {made} lines, {spent} chars")
                return
            spent += len(text)
            made += 1
            if not execute:
                print(f"[dry-run] {voice} {lid} ({len(text)} chars)")
                continue
            req = urllib.request.Request(
                f"{HOST}/v1/text-to-speech/{vmap['voices'][voice]['voice_id']}?output_format=mp3_44100_128",
                data=json.dumps({"text": text, "model_id": MODEL}).encode(),
                headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"})
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    audio = r.read()
            except urllib.error.HTTPError as e:
                sys.exit(f"HTTP {e.code} for {lid}: stopping (key not shown)")
            d.mkdir(parents=True, exist_ok=True)
            (d / f"{lid}.mp3").write_bytes(audio)
            print(f"generated {lid}")
    print(f"{'generated' if execute else 'would generate'} {made} lines, {spent} chars")


if __name__ == "__main__":
    main()
