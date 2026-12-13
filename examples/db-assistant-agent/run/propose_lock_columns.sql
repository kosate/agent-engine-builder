-- Tool-schema owner. Queue each starter column for individual review.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE
    request_id NUMBER;
    request_status VARCHAR2(32);
    registered_id NUMBER;
    decision_note DBA_DICT_REQUESTS.decision_note%TYPE;
BEGIN
    FOR c IN (
        SELECT column_value AS name FROM TABLE(SYS.ODCIVARCHAR2LIST(
            'SID', 'EVENT', 'STATE', 'BLOCKING_SESSION_STATUS', 'BLOCKING_INSTANCE', 'BLOCKING_SESSION'))
    ) LOOP
        DBA_DICT_REQUEST('V$SESSION', c.name, 'Starter columns for current lock waits',
            'https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SESSION.html',
            request_id, request_status, registered_id, decision_note);
    END LOOP;
END;
/
SELECT request_id, object_name, column_name, status, reason, source_ref
FROM DBA_DICT_REQUESTS WHERE object_name = 'V_$SESSION' ORDER BY request_id;
