import hashlib
import hmac
import json
import logging
import os

from app import AFTER

# Allow-list: anything not named here (message text, request bodies, exceptions) never reaches the log.
ALLOWED = ("request_id", "path", "status", "actor", "patient_ref")
_path = os.environ.get("LOG_KEY_FILE", "/run/secrets/log_key")
LOG_KEY = bytes.fromhex(open(_path).read().strip()) if os.path.exists(_path) else b""


def patient_ref(patient_id) -> str | None:
    if patient_id is None:
        return None
    return hmac.new(LOG_KEY, str(patient_id).encode(), hashlib.sha256).hexdigest()[:16]


class AllowListFormatter(logging.Formatter):
    def format(self, record):
        out = {"ts": self.formatTime(record), "level": record.levelname}
        out.update({k: getattr(record, k) for k in ALLOWED if getattr(record, k, None) is not None})
        return json.dumps(out)


def setup_logging() -> logging.Logger:
    handler = logging.StreamHandler()
    handler.setFormatter(AllowListFormatter() if AFTER else logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
    log = logging.getLogger("mediconnect")
    log.handlers[:] = [handler]
    log.setLevel(logging.INFO)
    log.propagate = False
    return log
