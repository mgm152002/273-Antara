CREATE TABLE incident_updates (
    update_id bigserial PRIMARY KEY,
    incident_id uuid NOT NULL REFERENCES incidents (incident_id),
    author_id text NOT NULL,
    kind text NOT NULL,
    text text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX incident_updates_incident_idx ON incident_updates (incident_id, created_at);
