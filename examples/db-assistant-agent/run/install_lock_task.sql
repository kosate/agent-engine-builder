-- Install in the tool schema. RUN_TASK can delegate the lock_wait_classes action here.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
CREATE OR REPLACE PROCEDURE DBA_DICT_LOCK_TASK(task IN CLOB, result OUT CLOB)
AUTHID CURRENT_USER AS
    input_doc JSON_OBJECT_T := JSON_OBJECT_T.parse(task);
    response JSON_OBJECT_T := JSON_OBJECT_T();
    requests JSON_ARRAY_T := JSON_ARRAY_T();
    item JSON_OBJECT_T;
    request_id NUMBER;
    request_status VARCHAR2(32);
    registered_id NUMBER;
    decision_note VARCHAR2(4000);
    actual_id NUMBER;
    rows_json CLOB;
    source_ref VARCHAR2(4000) := input_doc.get_string('source_ref');
BEGIN
    SELECT MAX(object_id) INTO actual_id FROM SYS.ALL_OBJECTS
    WHERE owner='SYS' AND object_name='V_$SESSION' AND object_type='VIEW';
    FOR c IN (
        SELECT column_value AS name FROM TABLE(SYS.ODCIVARCHAR2LIST(
            'SID', 'WAIT_CLASS', 'STATE', 'BLOCKING_SESSION_STATUS', 'EVENT'))
    ) LOOP
        DBA_DICT_REQUEST('V$SESSION', c.name, 'Classify current enqueue lock waits',
            source_ref, request_id, request_status, registered_id, decision_note);
        IF request_status <> 'REGISTERED' THEN
            item := JSON_OBJECT_T();
            item.put('column', c.name);
            item.put('request_id', request_id);
            item.put('status', request_status);
            IF decision_note IS NOT NULL THEN item.put('decision_note', decision_note); END IF;
            requests.append(item);
        ELSIF actual_id IS NOT NULL AND registered_id <> actual_id THEN
            response.put('status', 'OBJECT_CHANGED');
            result := response.to_clob();
            RETURN;
        END IF;
    END LOOP;
    IF requests.get_size() > 0 THEN
        response.put('status', 'PARTIAL');
        response.put('requests', requests);
        response.put('source_ref', source_ref);
    ELSIF actual_id IS NULL THEN
        response.put('status', 'ACCESS_UNAVAILABLE');
        response.put('required_access', 'Verify visibility and SELECT on SYS.V_$SESSION');
    ELSE
        -- Fixed SQL keeps the real SELECT under the caller's privileges. Delay
        -- parsing until all referenced columns (including predicates) are approved.
        EXECUTE IMMEDIATE q'~
            SELECT COALESCE(JSON_ARRAYAGG(JSON_OBJECT('sid' VALUE sid, 'wait_class' VALUE wait_class)
                            ORDER BY sid RETURNING CLOB), TO_CLOB('[]'))
            FROM (SELECT sid, wait_class FROM SYS.V_$SESSION
                  WHERE state = 'WAITING' AND blocking_session_status = 'VALID' AND event LIKE 'enq: %'
                  ORDER BY sid FETCH FIRST 50 ROWS ONLY)
        ~' INTO rows_json;
        response.put('status', 'SUCCEEDED');
        response.put('rows', JSON_ARRAY_T.parse(rows_json));
    END IF;
    result := response.to_clob();
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE NOT IN (-942, -1031) THEN RAISE; END IF;
    response.put('status', 'ACCESS_UNAVAILABLE');
    response.put('required_access', 'SELECT on SYS.V_$SESSION');
    response.put('oracle_code', SQLCODE);
    result := response.to_clob();
END;
/
SHOW ERRORS PROCEDURE DBA_DICT_LOCK_TASK
DECLARE
    n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM USER_OBJECTS WHERE object_name='DBA_DICT_LOCK_TASK'
        AND object_type='PROCEDURE' AND status='VALID';
    IF n <> 1 THEN RAISE_APPLICATION_ERROR(-20109, 'Lock task did not compile'); END IF;
END;
/
