-- Run in the tool schema after 01_core_tables.sql.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
CREATE TABLE IF NOT EXISTS DBA_DICT_REQUESTS (
    request_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    object_name  VARCHAR2(128) NOT NULL,
    column_name  VARCHAR2(128) NOT NULL,
    reason       VARCHAR2(1000 CHAR) NOT NULL,
    source_ref   VARCHAR2(1000 CHAR) NOT NULL,
    requested_at TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL,
    status       VARCHAR2(8) DEFAULT 'PENDING' NOT NULL
                 CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
    decision_note VARCHAR2(1000 CHAR),
    reviewed_by   VARCHAR2(128),
    reviewed_at   TIMESTAMP WITH TIME ZONE,
    UNIQUE (object_name, column_name)
);

-- Only submits or finds a request. Never queries the requested view.
CREATE OR REPLACE PROCEDURE DBA_DICT_REQUEST (
    p_view IN VARCHAR2, p_column IN VARCHAR2, p_reason IN VARCHAR2,
    p_source_ref IN VARCHAR2, p_id OUT NUMBER, p_status OUT VARCHAR2,
    p_object_id OUT NUMBER, p_decision_note OUT VARCHAR2
) AUTHID DEFINER AS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_name VARCHAR2(32767) := UPPER(TRIM(p_view));
    v_column VARCHAR2(32767) := UPPER(TRIM(p_column));
    FUNCTION registered_id RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT MAX(o.object_id) INTO v_id FROM DBA_DICT_OBJECTS o JOIN DBA_DICT_COLUMNS c
          ON c.owner = o.owner AND c.object_name = o.object_name
        WHERE o.owner = 'SYS' AND o.object_name = v_name AND c.column_name = v_column;
        RETURN v_id;
    END;
BEGIN
    IF SUBSTR(v_name, 1, 4) = 'SYS.' THEN
        v_name := SUBSTR(v_name, 5);
    END IF;
    IF SUBSTR(v_name, 1, 2) = 'V$' THEN
        v_name := 'V_$' || SUBSTR(v_name, 3);
    ELSIF SUBSTR(v_name, 1, 3) = 'GV$' THEN
        v_name := 'GV_$' || SUBSTR(v_name, 4);
    END IF;
    IF v_name IS NULL OR LENGTHB(v_name) > 128 OR
       NOT REGEXP_LIKE(v_name, '^[A-Z][A-Z0-9_$#]*$', 'c') OR
       v_column IS NULL OR LENGTHB(v_column) > 128 OR
       NOT REGEXP_LIKE(v_column, '^[A-Z][A-Z0-9_$#]*$', 'c') THEN
        RAISE_APPLICATION_ERROR(-20101, 'Expected a SYS view and a single column name');
    END IF;

    p_object_id := registered_id();
    IF p_object_id IS NOT NULL THEN
        p_id := NULL;
        p_status := 'REGISTERED';
        COMMIT;
        RETURN;
    END IF;
    IF TRIM(p_source_ref) IS NULL OR LENGTH(p_source_ref) > 1000 OR
       TRIM(p_reason) IS NULL OR LENGTH(p_reason) > 1000 THEN
        RAISE_APPLICATION_ERROR(-20102, 'Supply a source reference and reason (1-1000 characters each)');
    END IF;
    BEGIN
        INSERT INTO DBA_DICT_REQUESTS (object_name, column_name, reason, source_ref)
        VALUES (v_name, v_column, p_reason, p_source_ref)
        RETURNING request_id, status INTO p_id, p_status;
    EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
        SELECT request_id, status, decision_note INTO p_id, p_status, p_decision_note FROM DBA_DICT_REQUESTS
        WHERE object_name = v_name AND column_name = v_column;
        -- A reviewer can commit between the first lookup and the insert.
        IF p_status = 'APPROVED' THEN
            p_object_id := registered_id();
            p_status := CASE WHEN p_object_id IS NOT NULL THEN 'REGISTERED' ELSE 'REVIEW_REQUIRED' END;
        END IF;
    END;
    COMMIT;
EXCEPTION WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END;
/
SHOW ERRORS PROCEDURE DBA_DICT_REQUEST

-- The tool-schema owner reviews requests. Keep this procedure private to that account.
CREATE OR REPLACE PROCEDURE DBA_DICT_REVIEW (
    p_id IN NUMBER, p_decision IN VARCHAR2, p_note IN VARCHAR2
) AUTHID CURRENT_USER AS
    r DBA_DICT_REQUESTS%ROWTYPE;
    v_decision VARCHAR2(32) := UPPER(TRIM(p_decision));
    v_id NUMBER;
    v_column_id NUMBER;
    v_type VARCHAR2(128);
    v_alias VARCHAR2(128);
    v_existing_id NUMBER;
    PROCEDURE add_alias(p_name VARCHAR2) IS
        n NUMBER;
    BEGIN
        INSERT INTO DBA_DICT_ALIASES (alias_name, owner, object_name)
        VALUES (p_name, 'SYS', r.object_name);
    EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
        SELECT COUNT(*) INTO n FROM DBA_DICT_ALIASES
        WHERE alias_name = p_name AND owner = 'SYS' AND object_name = r.object_name;
        IF n = 0 THEN RAISE_APPLICATION_ERROR(-20106, 'Alias already assigned to another object'); END IF;
    END;
BEGIN
    SAVEPOINT dict_review_start;
    IF v_decision IS NULL OR v_decision NOT IN ('APPROVED', 'REJECTED')
       OR TRIM(p_note) IS NULL OR LENGTH(p_note) > 1000 THEN
        RAISE_APPLICATION_ERROR(-20103, 'Specify APPROVED or REJECTED and a decision note');
    END IF;
    SELECT * INTO r FROM DBA_DICT_REQUESTS WHERE request_id = p_id FOR UPDATE;
    IF r.status <> 'PENDING' THEN
        IF r.status = v_decision THEN RETURN; END IF;
        RAISE_APPLICATION_ERROR(-20104, 'Request already decided');
    END IF;
    IF v_decision = 'APPROVED' THEN
        BEGIN
            SELECT o.object_id, c.column_id, c.data_type INTO v_id, v_column_id, v_type
            FROM ALL_OBJECTS o JOIN ALL_TAB_COLUMNS c
              ON c.owner = o.owner AND c.table_name = o.object_name
            WHERE o.owner = 'SYS' AND o.object_type = 'VIEW'
              AND o.object_name = r.object_name AND c.column_name = r.column_name;
        EXCEPTION WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20105, 'SYS view or column missing or invisible to reviewer');
        END;
        BEGIN
            INSERT INTO DBA_DICT_OBJECTS (owner, object_name, object_id)
            VALUES ('SYS', r.object_name, v_id);
        EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
            SELECT object_id INTO v_existing_id FROM DBA_DICT_OBJECTS
            WHERE owner = 'SYS' AND object_name = r.object_name FOR UPDATE;
            IF v_existing_id <> v_id THEN
                RAISE_APPLICATION_ERROR(-20107, 'Object identity changed; review existing catalog entries');
            END IF;
        END;
        add_alias(r.object_name);
        v_alias := REGEXP_REPLACE(r.object_name, '^(G?V)_([$])', '\1\2');
        IF v_alias <> r.object_name THEN add_alias(v_alias); END IF;
        MERGE INTO DBA_DICT_COLUMNS d
        USING (SELECT 'SYS' AS owner, r.object_name AS object_name, r.column_name AS column_name FROM dual) s
        ON (d.owner = s.owner AND d.object_name = s.object_name AND d.column_name = s.column_name)
        WHEN MATCHED THEN UPDATE SET column_id = v_column_id, data_type = v_type
        WHEN NOT MATCHED THEN INSERT (owner, object_name, column_name, column_id, data_type)
             VALUES (s.owner, s.object_name, s.column_name, v_column_id, v_type);
    END IF;
    UPDATE DBA_DICT_REQUESTS SET status = v_decision, decision_note = p_note,
        reviewed_by = SYS_CONTEXT('USERENV','SESSION_USER'), reviewed_at = SYSTIMESTAMP
    WHERE request_id = p_id;
EXCEPTION WHEN OTHERS THEN
    ROLLBACK TO dict_review_start;
    RAISE;
END;
/
SHOW ERRORS PROCEDURE DBA_DICT_REVIEW
DECLARE
    valid_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO valid_count FROM USER_OBJECTS
    WHERE object_type = 'PROCEDURE' AND object_name IN ('DBA_DICT_REQUEST','DBA_DICT_REVIEW') AND status='VALID';
    IF valid_count <> 2 THEN RAISE_APPLICATION_ERROR(-20108, 'Dictionary procedures did not compile'); END IF;
END;
/
