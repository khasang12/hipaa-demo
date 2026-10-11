import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from app import AFTER

# Stored with every value so a future key rotation can tell which key to use.
KEY_ID = b"k1"
_path = os.environ.get("MASTER_KEY_FILE", "/run/secrets/master_key")
# ponytail: master key encrypts fields directly; KMS would wrap a per-record data key (envelope) instead.
KEY = bytes.fromhex(open(_path).read().strip()) if os.path.exists(_path) else None


def encrypt(plaintext: str) -> bytes:
    nonce = os.urandom(12)
    return KEY_ID + nonce + AESGCM(KEY).encrypt(nonce, plaintext.encode(), KEY_ID)


def decrypt(blob: bytes) -> str:
    if blob[:2] != KEY_ID:
        raise ValueError("unknown key id")
    return AESGCM(KEY).decrypt(blob[2:14], blob[14:], KEY_ID).decode()


def enc(value):
    return encrypt(str(value)) if AFTER and value is not None else value


def dec(value):
    return decrypt(bytes(value)) if isinstance(value, (bytes, memoryview)) else value
