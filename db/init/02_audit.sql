-- No FK to patients: audit rows must outlive the records they describe.
CREATE TABLE audit_log (
  id bigserial PRIMARY KEY,
  at timestamptz NOT NULL DEFAULT now(),
  actor text,
  actor_role text,
  action text NOT NULL,
  patient_id uuid,
  resource text,
  result text NOT NULL,
  source_ip inet
);

CREATE FUNCTION audit_log_append_only() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'audit_log is append-only (% blocked)', TG_OP;
END $$;

-- Statement level so it fires even when no rows match, and also covers TRUNCATE.
CREATE TRIGGER audit_log_append_only
  BEFORE UPDATE OR DELETE OR TRUNCATE ON audit_log
  FOR EACH STATEMENT EXECUTE FUNCTION audit_log_append_only();

GRANT SELECT, INSERT ON audit_log TO app;
GRANT USAGE ON SEQUENCE audit_log_id_seq TO app;
