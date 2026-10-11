-- PHI column types come from the compose mode file: text/date (before) or bytea ciphertext (after).
\getenv phi_text PHI_TEXT
\getenv phi_date PHI_DATE
\getenv app_pw APP_DB_PASSWORD

CREATE TABLE patients (
  id uuid PRIMARY KEY,
  mrn text UNIQUE NOT NULL,
  full_name :phi_text,
  dob :phi_date,
  phone :phi_text,
  email text,
  address text,
  synthetic boolean NOT NULL DEFAULT true
);

CREATE TABLE appointments (
  id uuid PRIMARY KEY,
  patient_id uuid NOT NULL REFERENCES patients ON DELETE CASCADE,
  starts_at timestamptz,
  clinician text,
  reason text
);

CREATE TABLE clinical_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  patient_id uuid NOT NULL REFERENCES patients ON DELETE CASCADE,
  diagnosis :phi_text,
  note :phi_text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE ROLE app LOGIN PASSWORD :'app_pw';
GRANT SELECT, INSERT ON patients, appointments, clinical_notes TO app;
