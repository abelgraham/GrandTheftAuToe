# Aaron, Johnny and Oz dialogue

The game reads local Godot resources from `assets/audio/voices/<character>/`. No network, credentials or subscription are needed to play the dialogue. The manifest links stable dialogue IDs to subtitle text and audio files. The recordings are public in the GitHub release. Use only voices and recordings authorized for that distribution.

## Development

The commands below default to Aaron. Append `--character johnny` to each command to work on Johnny. Use `--character oz` for Oz. His cached clips are loudness-normalized with FFmpeg and stored as 22.05 kHz mono PCM for mouth animation. Each character has a separate test and manifest. If the subtitle contains a keyboard hint, an optional `spoken_text` field supplies the words sent to the voice service.

Use Godot 4.8, Python 3 and Linux. Set `GODOT_BIN` if Godot is outside PATH. Set `ELEVENLABS_API_KEY` only in the development environment using a secret manager or a hidden shell prompt. Never put it in game settings, source, command arguments, chat, or a committed file.

1. Set `voice_id` and `test_id` in the manifest. Give each new line a unique ID, exact text and matching `res://assets/audio/voices/<character>/<id>.res` path. For story dialogue, keep the text identical in MissionData. Elsewhere call `MissionData.aaron_text(id)`.
2. Run `python3 tools/aaron_voice.py estimate` for an offline estimate at one credit per character for Multilingual v2. Actual account pricing may differ.
3. Run `python3 tools/aaron_voice.py test`. Only the test line may incur a charge. Godot decodes it and measures audio through the HUD player. Listen to the performance before committing a new voice.
4. Run `python3 tools/aaron_voice.py batch`. It checks the test fingerprint and replays it before requesting missing lines. Each successful request is cached before conversion. A changed voice, model, format or text invalidates that request.
5. Unset the key. Run `python3 tools/aaron_voice.py verify` for offline hash and playback checks. Commit the manifest and matching resources together.

The development cache lives under `$XDG_CACHE_HOME/GrandTheftAuToe/elevenlabs` (defaults to `~/.cache`). It contains raw MP3s, never credentials. Keep it private. A pending marker after an interrupted request blocks silent retries. Check the provider history and recover the corresponding MP3 into the cache under the same fingerprint before retrying. Remove a pending marker without recovering the file only if you verified the request was never charged.
