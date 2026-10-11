def write(conn, user: dict, action: str, patient_id, resource: str, result: str, source_ip: str | None):
    conn.execute(
        "INSERT INTO audit_log (actor, actor_role, action, patient_id, resource, result, source_ip)"
        " VALUES (%s, %s, %s, %s, %s, %s, %s)",
        (user["name"], user["role"], action, patient_id, resource, result, source_ip),
    )


def query(conn, patient_id, since):
    return conn.execute(
        "SELECT id, at, actor, actor_role, action, patient_id, resource, result, host(source_ip) AS source_ip"
        " FROM audit_log"
        " WHERE (%(pid)s::uuid IS NULL OR patient_id = %(pid)s)"
        " AND (%(since)s::timestamptz IS NULL OR at >= %(since)s)"
        " ORDER BY at",
        {"pid": patient_id, "since": since},
    ).fetchall()
