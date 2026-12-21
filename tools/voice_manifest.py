#!/usr/bin/env python3
"""Offline voice manifest (NO network, no secrets). Parses scripts/core/npc_lines.gd and writes
voice_manifest.json: each line id, text, voice dir, voice id placeholder, estimated characters and
cost at --price-per-char, and whether audio is already cached. Use it to set a budget for
tools/voice_generate.py.

  python3 tools/voice_manifest.py [--price-per-char 0.0003] [--out voice_manifest.json]
"""
import argparse, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXTS = ("res", "ogg", "mp3")
NEVER = {"aaron", "johnny"}


def block(src, name):
    m = re.search(r"^const %s\s*:?=\s*\{" % name, src, re.M)
    if not m:
        return ""
    i, depth = m.end(), 1
    while depth and i < len(src):
        c = src[i]
        if c == '"':  # skip string
            i += 1
            while src[i] != '"':
                i += 2 if src[i] == "\\" else 1
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1
    return src[m.end():i - 1]


def parse_bank(src):
    bank, cur = {}, None
    for line in block(src, "BANK").splitlines():
        s = line.strip()
        m = re.match(r'^"([^"]+)":\s*\[$', s)
        if m:
            cur = m.group(1)
            bank[cur] = []
        elif cur and s.startswith('"'):
            bank[cur].append(json.loads(re.match(r'("(?:[^"\\]|\\.)*"),?', s).group(1)))
        elif s.startswith("]"):
            cur = None
    return bank


def spoken(text):
    return re.sub(r"\s*[\[(][A-Za-z0-9 /]{1,4}[\])]", "", text).strip()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--price-per-char", type=float, default=None)
    ap.add_argument("--out", default=str(ROOT / "voice_manifest.json"))
    a = ap.parse_args()
    vmap = json.loads((ROOT / "tools/voice_map.json").read_text())
    price = a.price_per_char if a.price_per_char is not None else vmap.get("price_per_char_usd", 0.0003)
    src = (ROOT / "scripts/core/npc_lines.gd").read_text()
    bank = parse_bank(src)
    cat_voice = dict(re.findall(r'"([^"]+)":\s*"([^"]+)"', block(src, "CAT_VOICE")))
    lines, totals = [], {}
    for cat, texts in bank.items():
        voice = cat_voice.get(cat) or (cat.split(".")[0] if "." in cat else "")
        dotted = "." in cat or cat in cat_voice
        for i, t in enumerate(texts):
            lid = ("%s.%d" if dotted else "npc.%s.%d") % (cat, i)
            if not voice:
                continue
            cached = any((ROOT / "assets/audio/voices" / voice / f"{lid}.{e}").exists() for e in EXTS)
            n = len(spoken(t))
            info = vmap["voices"].get(voice, {})
            lines.append({
                "id": lid, "text": t, "voice": voice,
                "voice_id": info.get("voice_id", "UNMAPPED"),
                "authorized": bool(info.get("authorized", False)) and voice not in NEVER,
                "chars": n, "est_cost_usd": round(n * price, 4), "cached": cached,
            })
            tt = totals.setdefault(voice, {"lines": 0, "chars": 0, "missing_lines": 0, "missing_chars": 0})
            tt["lines"] += 1
            tt["chars"] += n
            if not cached:
                tt["missing_lines"] += 1
                tt["missing_chars"] += n
    for v in totals.values():
        v["missing_cost_usd"] = round(v["missing_chars"] * price, 4)
    out = {"price_per_char_usd": price, "totals_by_voice": totals, "lines": lines}
    Path(a.out).write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    miss = sum(v["missing_chars"] for v in totals.values())
    print(f"{len(lines)} voiced lines, {miss} uncached chars, est ${miss * price:.2f} at ${price}/char -> {a.out}")
    for k, v in sorted(totals.items()):
        print(f"  {k:12} lines {v['lines']:4} missing {v['missing_lines']:4} chars {v['missing_chars']:6} ${v['missing_cost_usd']}")


if __name__ == "__main__":
    sys.exit(main())
