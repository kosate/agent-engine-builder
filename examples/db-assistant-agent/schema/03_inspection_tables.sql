-- Private payloads, never enqueued in TEQ. Limits count characters, not bytes.
CREATE TABLE DBA_INSPECTION_HEAD (
 request_id VARCHAR2(32) PRIMARY KEY,
 characters NUMBER DEFAULT 0 NOT NULL,
 loss_count NUMBER DEFAULT 0 NOT NULL,
 updated_at TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE TABLE DBA_INSPECTION_STEPS (
 request_id VARCHAR2(32) REFERENCES DBA_INSPECTION_HEAD(request_id) ON DELETE CASCADE,
 span_id VARCHAR2(32), context_json CLOB CHECK(context_json IS JSON),
 input_json CLOB CHECK(input_json IS JSON), output_json CLOB CHECK(output_json IS JSON),
 characters NUMBER NOT NULL,
 PRIMARY KEY(request_id,span_id)
);
