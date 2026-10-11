import os

import jwt
from fastapi import Header, HTTPException, Request

from app import AFTER

JWKS = jwt.PyJWKClient(os.environ.get("JWKS_URL", "http://keycloak:8080/realms/mediconnect/protocol/openid-connect/certs"))
ROLES = ("admin", "doctor", "receptionist")

POLICY = {
    "read_patient": {"doctor", "receptionist", "admin"},
    "read_appointments": {"doctor", "receptionist", "admin"},
    "read_notes": {"doctor", "admin"},
    "write_notes": {"doctor"},
    "read_audit": {"admin"},
}


def allowed(role: str | None, action: str) -> bool:
    return not AFTER or role in POLICY[action]


def current_user(request: Request, authorization: str | None = Header(None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "missing bearer token")
    token = authorization[7:]
    try:
        if AFTER:
            # ponytail: no iss/aud check; tokens are fetched via localhost:8081 so iss differs from the internal URL.
            key = JWKS.get_signing_key_from_jwt(token).key
            claims = jwt.decode(token, key, algorithms=["RS256"], options={"verify_aud": False})
        else:
            claims = jwt.decode(token, options={"verify_signature": False})
    except jwt.PyJWTError:
        if AFTER:
            raise HTTPException(401, "invalid token")
        claims = {}
    roles = claims.get("realm_access", {}).get("roles", [])
    user = {"name": claims.get("preferred_username", "unknown"), "role": next((r for r in ROLES if r in roles), None)}
    request.state.actor = user["name"]
    return user
