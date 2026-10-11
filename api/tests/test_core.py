"""Run inside the api container: python tests/test_core.py (or pytest)."""
import logging
import os

os.environ["SECURITY_MODE"] = "after"

from cryptography.exceptions import InvalidTag  # noqa: E402

from app import crypto, logging_filter  # noqa: E402
from app.auth import allowed  # noqa: E402

PID = "00000000-0000-4000-8000-000000000001"


def test_rbac_minimum_necessary():
    assert not allowed("receptionist", "read_notes")
    assert not allowed("receptionist", "write_notes")
    assert allowed("receptionist", "read_patient")
    assert allowed("doctor", "read_notes")
    assert not allowed("doctor", "read_audit")
    assert allowed("admin", "read_audit")
    assert not allowed(None, "read_patient")


def test_crypto_round_trip():
    crypto.KEY = os.urandom(32)
    a, b = crypto.encrypt("Tran Thi Demo"), crypto.encrypt("Tran Thi Demo")
    assert b"Tran" not in a and a != b  # random nonce per value
    assert crypto.decrypt(a) == "Tran Thi Demo"
    tampered = a[:-1] + bytes([a[-1] ^ 1])
    try:
        crypto.decrypt(tampered)
        raise AssertionError("tampered ciphertext accepted")
    except InvalidTag:
        pass


def test_log_masking():
    logging_filter.LOG_KEY = os.urandom(32)
    record = logging.LogRecord("t", logging.ERROR, __file__, 1, "body %s", ({"full_name": "Tran Thi Demo"},), None)
    record.path, record.status, record.patient_ref = "/patients/{id}/notes", 422, logging_filter.patient_ref(PID)
    record.full_name = "Tran Thi Demo"  # not on the allow-list
    line = logging_filter.AllowListFormatter().format(record)
    assert "Tran" not in line and PID not in line
    assert '"status": 422' in line
    assert logging_filter.patient_ref(PID) == logging_filter.patient_ref(PID) != PID


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
