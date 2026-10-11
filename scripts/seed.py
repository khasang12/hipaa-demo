"""Synthetic data only. Runs inside the api container so PHI goes through app.crypto (encrypted in after mode)."""
import os
import random
import uuid
from datetime import date, datetime, timedelta, timezone

import psycopg
from faker import Faker

from app.crypto import enc

DEMO_ID = uuid.UUID("00000000-0000-4000-8000-000000000001")
DEMO_NAME, DEMO_DOB, DEMO_DIAG = "Tran Thi Demo", date(1985, 3, 14), "Type 2 diabetes mellitus (E11.9)"
DIAGNOSES = ["Essential hypertension (I10)", "Asthma (J45.909)", "Major depressive disorder (F32.9)",
             "Hyperlipidemia (E78.5)", "Migraine (G43.909)", "Gastroesophageal reflux (K21.9)", DEMO_DIAG]
CLINICIANS = ["dr.minh", "dr.an", "dr.binh"]

Faker.seed(42)
random.seed(42)
fake = Faker("vi_VN")
now = datetime.now(timezone.utc)


def uid():
    return uuid.UUID(int=random.getrandbits(128), version=4)


patients = [DEMO_ID] + [uid() for _ in range(49)]
# Demo patient always owns the first appointments and notes so every demo has data to show.
appt_owners = patients[:1] * 2 + [random.choice(patients) for _ in range(118)]
note_owners = patients[:1] * 2 + [random.choice(patients) for _ in range(78)]

with psycopg.connect(os.environ["DATABASE_URL"], user="postgres", password=os.environ["PGPASSWORD"]) as conn:
    conn.execute("TRUNCATE patients CASCADE")
    for i, pid in enumerate(patients):
        demo = i == 0
        conn.execute(
            "INSERT INTO patients (id, mrn, full_name, dob, phone, email, address, synthetic)"
            " VALUES (%s, %s, %s, %s, %s, %s, %s, true)",
            (pid, f"SYN-{i + 1:04d}",
             enc(DEMO_NAME if demo else fake.name()),
             enc(DEMO_DOB if demo else fake.date_of_birth(minimum_age=1, maximum_age=90)),
             enc(fake.phone_number()), fake.email(), fake.address().replace("\n", ", ")),
        )
    for pid in appt_owners:
        conn.execute(
            "INSERT INTO appointments VALUES (%s, %s, %s, %s, %s)",
            (uid(), pid, now + timedelta(hours=random.randint(-720, 720)), random.choice(CLINICIANS), "Video consultation"),
        )
    for i, pid in enumerate(note_owners):
        conn.execute(
            "INSERT INTO clinical_notes (id, patient_id, diagnosis, note, created_at) VALUES (%s, %s, %s, %s, %s)",
            (uid(), pid, enc(DEMO_DIAG if i == 0 else random.choice(DIAGNOSES)),
             enc("SYNTHETIC: " + fake.sentence(nb_words=12)), now - timedelta(days=random.randint(0, 365))),
        )
print(f"seeded {len(patients)} patients, {len(appt_owners)} appointments, {len(note_owners)} notes (synthetic)")
