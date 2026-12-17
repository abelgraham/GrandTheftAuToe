"""Development only. No network activity unless test or batch is explicitly requested."""
import argparse
import fcntl
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "GrandTheftAuToe/elevenlabs"
FORMAT = "mp3_44100_128"


_KEY = r"(?:[A-Z0-9]|F(?:[1-9]|1[0-2])|(?i:space|enter|esc|escape|shift|ctrl|tab|lmb|rmb))"
_HINT = re.compile(rf"\({_KEY}(?: at (?:his|her|the) door)?\)|\[{_KEY}\]")


def speech_text(line):
    """Keep control prompts in the subtitle only, before hashing or billing."""
    text = line.get("spoken_text", line["text"])
    if _HINT.search(text):
        text = re.sub(r"[ \t]+", " ", _HINT.sub("", text)).strip()
        text = re.sub(r" +([,.!?;:])", r"\1", text)
    if not text.strip():
        raise SystemExit("Control-only subtitle needs a spoken_text override.")
    return text


def digest(data):
    return hashlib.sha256(data).hexdigest()


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, path)


def request_audio(voice, body, cache):
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        raise SystemExit("ELEVENLABS_API_KEY is required for uncached lines.")
    # No redirects, no credentials in URLs or command arguments, no automatic retries.
    conn = http.client.HTTPSConnection("api.elevenlabs.io", timeout=60)
    marker = cache.with_suffix(".pending")
    if marker.exists():
        raise SystemExit(f"Uncertain prior charge. Check ElevenLabs history before retrying {marker.name}.")
    marker.touch()
    try:
        conn.request("POST", f"/v1/text-to-speech/{voice}?output_format={FORMAT}",
                     json.dumps(body).encode(), {"Content-Type": "application/json",
                     "Accept": "audio/mpeg", "xi-api-key": key})
        response = conn.getresponse()
        data = response.read()
        if response.status != 200:
            if 400 <= response.status < 500:
                marker.unlink()
            raise SystemExit(f"Speech request rejected (HTTP {response.status}). No retries.")
        if not data or not response.getheader("Content-Type", "").startswith("audio/"):
            raise SystemExit("Unexpected response. Check history before retrying.")
        atomic(cache, data)
        marker.unlink()
        count = response.getheader("character-cost", "")
        if count.isdigit():
            print("Reported character cost:", count)
    finally:
        conn.close()


def run_godot(character, mode, *args):
    godot = os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        godot = next((Path.home()/".var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions").glob("Godot_v4_8-*/Godot*.x86_64"), None)
    if not godot:
        raise SystemExit("Set GODOT_BIN to Godot 4.8.")
    env = os.environ.copy()
    env.pop("ELEVENLABS_API_KEY", None)
    with tempfile.TemporaryDirectory() as tmp:
        env.update(XDG_DATA_HOME=tmp, ROCKIN101_RADIO="off")
        result = subprocess.run([godot, "--headless", "--path", ROOT, "-s",
            "tools/voice_check.gd", "--", character, mode, *args], env=env, timeout=360 if mode == "play" and args[0] == "all" else 45,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        print(result.stdout.strip())
        if result.returncode or "VOICE_OK" not in result.stdout or "SCRIPT ERROR" in result.stdout:
            raise SystemExit("Godot audio validation failed. No further requests.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["estimate", "test", "batch", "verify"])
    voices = sorted(p.parent.name for p in (ROOT / "assets/audio/voices").glob("*/manifest.json"))
    parser.add_argument("--character", choices=voices, default="aaron")
    options = parser.parse_args()
    action, character = options.action, options.character
    folder = ROOT / "assets/audio/voices" / character
    manifest = folder / "manifest.json"
    config = json.loads(manifest.read_text())
    voice, model = config["voice_id"], config["model_id"]
    if not re.fullmatch("[A-Za-z0-9_-]+", voice) or model != "eleven_multilingual_v2":
        raise SystemExit("Check voice ID or update model pricing before generation.")
    CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock = (CACHE / "generation.lock").open("a")
    fcntl.flock(lock, fcntl.LOCK_EX)
    entries = {}
    missing = {}
    for line in config["lines"]:
        name = line["id"]
        if (name in entries or not re.fullmatch("[a-z0-9_.-]+", name)
                or line["audio"] != f"res://assets/audio/voices/{character}/{name}.res"
                or not line["text"].strip()):
            raise SystemExit("Invalid or duplicate dialogue entry.")
        body = {"model_id": model, "text": speech_text(line)}
        fingerprint = digest(json.dumps([voice, FORMAT, body], sort_keys=True).encode())
        cache = CACHE / (fingerprint + ".mp3")
        target = folder / (name + ".res")
        current = ((character != "oz" or line.get("mix") == "speech-18")
                   and line.get("request_sha256") == fingerprint and target.exists()
                   and line.get("audio_sha256") == digest(target.read_bytes()))
        entries[name] = line, body, fingerprint, cache, target, current
        if not current and not cache.exists():
            missing[fingerprint] = len(body["text"])
    test = config["test_id"]
    test_cost = missing.get(entries[test][2], 0)
    print(f"{len(entries)} lines. Estimated new credits: test {test_cost}, remaining {sum(missing.values())-test_cost}, total {sum(missing.values())}.", flush=True)
    if action == "estimate":
        return
    if action == "batch":
        if not entries[test][-1]:
            raise SystemExit("Run test for this voice and line first.")
        run_godot(character, "play", test)
    for name in ([test] if action == "test" else entries):
        line, body, fingerprint, cache, target, current = entries[name]
        if not current:
            if action == "verify":
                raise SystemExit(f"Missing or stale line: {name}")
            if not cache.exists():
                print("Generating", name, flush=True)
                request_audio(voice, body, cache)
            if character == "oz":
                # Oz's animated muzzle samples mono 16-bit PCM.
                with tempfile.TemporaryDirectory() as tmp:
                    wav = Path(tmp) / "speech.wav"
                    subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", cache,
                                    "-af", "loudnorm=I=-18:TP=-2:LRA=8", "-ar", "22050", "-ac", "1", "-c:a", "pcm_s16le", wav],
                                   check=True, env={"PATH": os.environ["PATH"]})
                    run_godot(character, "pack", name, wav)
            else:
                run_godot(character, "pack", name, cache)
            if character == "oz":
                line["mix"] = "speech-18"
            line.update(request_sha256=fingerprint, audio_sha256=digest(target.read_bytes()))
            atomic(manifest, (json.dumps(config, indent=2) + "\n").encode())
    run_godot(character, "play", test if action == "test" else "all")


if __name__ == "__main__":
    main()
