"""Shared dev-only ElevenLabs helpers. The key is read in-process and never printed or written.
Used by voice_cast.py and voice_build.py. Game code never imports or calls this."""
import json, os, re, sys, urllib.request, urllib.error
from pathlib import Path

HOST = "https://api.elevenlabs.io"
CACHE = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "GrandTheftAuToe/elevenlabs"
LEDGER = CACHE / "chars_spent.txt"   # characters billed by these two scripts
CAP = int(os.getenv("VOICE_CHAR_CAP", "40000"))


class ApiError(Exception):
    def __init__(self, status, message):
        super().__init__(f"HTTP {status}: {message}")
        self.status, self.message = status, message


def _key():
    k = os.environ.get("ELEVENLABS_API_KEY")
    if not k:
        path = os.environ.get("ELEVENLABS_KEY_FILE")
        if not path:
            sys.exit("Set ELEVENLABS_API_KEY or ELEVENLABS_KEY_FILE.")
        k = Path(path).read_text().strip()
    return k


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None


def call(path, body=None):
    req = urllib.request.Request(HOST + path, data=None if body is None else json.dumps(body).encode(),
                                 headers={"xi-api-key": _key(), "Content-Type": "application/json"})
    try:
        with urllib.request.build_opener(_NoRedirect).open(req, timeout=120) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        msg = re.sub(r"sk_\w+", "sk_[redacted]", e.read().decode(errors="replace"))[:300]
        raise ApiError(e.code, msg) from None


def spent():
    return int(LEDGER.read_text()) if LEDGER.exists() else 0


def charge(n):
    """Reserve n characters against the hard cap before a billable request."""
    CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    total = spent() + n
    if total > CAP:
        sys.exit(f"Character cap {CAP} would be exceeded ({total}). Stopping.")
    LEDGER.write_text(str(total))


def refund(n):
    LEDGER.write_text(str(spent() - n))


def fatal(e):
    if e.status in (401, 402, 429) or "quota" in e.message.lower():
        sys.exit(f"Stopping: {e}")
