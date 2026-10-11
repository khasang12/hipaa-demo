import os
import re
import uuid
from datetime import datetime
from uuid import UUID

import psycopg
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from psycopg.rows import dict_row
from pydantic import BaseModel

from app import AFTER, audit
from app.auth import allowed, current_user
from app.crypto import dec, enc
from app.logging_filter import patient_ref, setup_logging

DSN = os.environ["DATABASE_URL"]
UUID_RE = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
DEMOGRAPHICS = ("id", "full_name", "phone")

log = setup_logging()
app = FastAPI(title="MediConnect API")


class NoteIn(BaseModel):
    diagnosis: str
    note: str


def db():
    # ponytail: one connection per request; add psycopg_pool if load ever matters.
    with psycopg.connect(DSN, autocommit=True, row_factory=dict_row) as conn:
        yield conn


def authorize(request: Request, conn, user: dict, action: str, patient_id=None):
    ok = allowed(user["role"], action)
    if AFTER:
        ip = request.headers.get("x-real-ip", request.client.host)
        audit.write(conn, user, action, patient_id, request.url.path, "allowed" if ok else "denied", ip)
    if not ok:
        raise HTTPException(403, "forbidden: minimum necessary")


def decrypt_row(row: dict) -> dict:
    return {k: dec(v) for k, v in row.items()}


@app.middleware("http")
async def log_requests(request: Request, call_next):
    response = await call_next(request)
    if AFTER:
        match = UUID_RE.search(request.url.path)
        log.info("request", extra={
            "request_id": uuid.uuid4().hex,
            "path": UUID_RE.sub("{id}", request.url.path),
            "status": response.status_code,
            "actor": getattr(request.state, "actor", None),
            "patient_ref": patient_ref(match and match.group()),
        })
    else:
        log.info("%s %s %s", request.method, request.url.path, response.status_code)
    return response


@app.exception_handler(RequestValidationError)
async def invalid_body(request: Request, exc: RequestValidationError):
    if not AFTER:
        log.error("invalid request body on %s: %s", request.url.path, exc.body)
    # Generic message on purpose: FastAPI's default 422 echoes the submitted (PHI) input back.
    return JSONResponse({"detail": "invalid request body"}, status_code=422)


@app.get("/healthz")
def healthz():
    return {"status": "ok", "mode": "after" if AFTER else "before"}


@app.get("/patients/{pid}")
def get_patient(pid: UUID, request: Request, user=Depends(current_user), conn=Depends(db)):
    authorize(request, conn, user, "read_patient", pid)
    row = conn.execute("SELECT * FROM patients WHERE id = %s", (pid,)).fetchone()
    if not row:
        raise HTTPException(404, "not found")
    row = decrypt_row(row)
    if AFTER and user["role"] == "receptionist":
        row = {k: row[k] for k in DEMOGRAPHICS}
    return row


@app.get("/patients/{pid}/appointments")
def get_appointments(pid: UUID, request: Request, user=Depends(current_user), conn=Depends(db)):
    authorize(request, conn, user, "read_appointments", pid)
    return conn.execute("SELECT * FROM appointments WHERE patient_id = %s ORDER BY starts_at", (pid,)).fetchall()


@app.get("/patients/{pid}/notes")
def get_notes(pid: UUID, request: Request, user=Depends(current_user), conn=Depends(db)):
    authorize(request, conn, user, "read_notes", pid)
    rows = conn.execute("SELECT * FROM clinical_notes WHERE patient_id = %s ORDER BY created_at", (pid,)).fetchall()
    return [decrypt_row(r) for r in rows]


@app.post("/patients/{pid}/notes", status_code=201)
def add_note(pid: UUID, body: NoteIn, request: Request, user=Depends(current_user), conn=Depends(db)):
    authorize(request, conn, user, "write_notes", pid)
    if not AFTER:
        log.info("new note for %s: %s", pid, body.model_dump())
    row = conn.execute(
        "INSERT INTO clinical_notes (patient_id, diagnosis, note) VALUES (%s, %s, %s) RETURNING id",
        (pid, enc(body.diagnosis), enc(body.note)),
    ).fetchone()
    return row


@app.get("/audit")
def get_audit(request: Request, patient_id: UUID | None = None, since: datetime | None = None,
              user=Depends(current_user), conn=Depends(db)):
    authorize(request, conn, user, "read_audit", patient_id)
    return audit.query(conn, patient_id, since)
