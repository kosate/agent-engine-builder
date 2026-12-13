-- Tool owner. The only runtime data source is the current instance's V_$SQLSTATS.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET DEFINE OFF
CREATE OR REPLACE PROCEDURE DBA_TOP_SQL_TASK(result OUT CLOB)
AUTHID CURRENT_USER AS
    reference_url CONSTANT VARCHAR2(300) :=
        'https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SQLSTATS.html';
    sample_sql CONSTANT VARCHAR2(1000) := q'~
        SELECT COALESCE(JSON_ARRAYAGG(
            JSON_ARRAY(sql_id, elapsed_time, executions RETURNING VARCHAR2) RETURNING CLOB),
            TO_CLOB('[]'))
        FROM SYS.V_$SQLSTATS
        WHERE sql_id IS NOT NULL AND elapsed_time IS NOT NULL AND executions IS NOT NULL~';
    first_sample CLOB;
    last_sample CLOB;
    started_at TIMESTAMP WITH TIME ZONE;
    ended_at TIMESTAMP WITH TIME ZONE;
    rows_json CLOB;
    response JSON_OBJECT_T := JSON_OBJECT_T();
    requests JSON_ARRAY_T := JSON_ARRAY_T();
    item JSON_OBJECT_T;
    actual_id NUMBER;
    registered_id NUMBER;
    request_id NUMBER;
    decision VARCHAR2(32);
    note VARCHAR2(4000);
BEGIN
    SELECT MAX(object_id) INTO actual_id FROM SYS.ALL_OBJECTS
    WHERE owner='SYS' AND object_name='V_$SQLSTATS' AND object_type='VIEW';
    FOR c IN (
        SELECT 'SQL_ID' col, 'Match the same SQL statement in both samples' reason FROM dual
        UNION ALL SELECT 'ELAPSED_TIME', 'Rank statements by elapsed time added during the interval' FROM dual
        UNION ALL SELECT 'EXECUTIONS', 'Count executions added during the same interval' FROM dual
    ) LOOP
        DBA_DICT_REQUEST('V$SQLSTATS', c.col, c.reason, reference_url,
            request_id, decision, registered_id, note);
        IF decision <> 'REGISTERED' THEN
            item := JSON_OBJECT_T();
            item.put('owner','SYS'); item.put('object_name','V_$SQLSTATS');
            item.put('column',c.col); item.put('request_id',request_id);
            item.put('status',decision); item.put('reason',c.reason);
            IF note IS NOT NULL THEN item.put('decision_note',note); END IF;
            requests.append(item);
        ELSIF actual_id IS NOT NULL AND registered_id <> actual_id THEN
            response.put('status','OBJECT_CHANGED'); result := response.to_clob(); RETURN;
        END IF;
    END LOOP;
    IF requests.get_size() > 0 THEN
        response.put('status','PARTIAL'); response.put('requests',requests);
        response.put('source_ref',reference_url); result := response.to_clob(); RETURN;
    END IF;
    IF actual_id IS NULL THEN
        response.put('status','ACCESS_UNAVAILABLE'); response.put('required_access','SELECT on SYS.V_$SQLSTATS');
        result := response.to_clob(); RETURN;
    END IF;

    started_at := SYSTIMESTAMP;
    EXECUTE IMMEDIATE sample_sql INTO first_sample;
    DBMS_SESSION.SLEEP(60);
    ended_at := SYSTIMESTAMP;
    EXECUTE IMMEDIATE sample_sql INTO last_sample;

    SELECT COALESCE(JSON_ARRAYAGG(JSON_OBJECT(
               'rank' VALUE position, 'sql_id' VALUE sql_id,
               'elapsed_seconds' VALUE elapsed_us / 1000000, 'executions' VALUE runs)
               ORDER BY position RETURNING CLOB), TO_CLOB('[]'))
    INTO rows_json
    FROM (
        SELECT b.sql_id, b.elapsed_us-a.elapsed_us elapsed_us, b.runs-a.runs runs,
               ROW_NUMBER() OVER (ORDER BY b.elapsed_us-a.elapsed_us DESC, b.sql_id) position
        FROM JSON_TABLE(first_sample, '$[*]' COLUMNS (
            sql_id VARCHAR2(13) PATH '$[0]', elapsed_us NUMBER PATH '$[1]', runs NUMBER PATH '$[2]')) a
        JOIN JSON_TABLE(last_sample, '$[*]' COLUMNS (
            sql_id VARCHAR2(13) PATH '$[0]', elapsed_us NUMBER PATH '$[1]', runs NUMBER PATH '$[2]')) b
          ON a.sql_id=b.sql_id
        WHERE b.elapsed_us>a.elapsed_us AND b.runs>=a.runs
    ) WHERE position<=5;
    response.put('status','SUCCEEDED');
    response.put('started_at',TO_CHAR(SYS_EXTRACT_UTC(started_at),'YYYY-MM-DD"T"HH24:MI:SS.FF3"Z"'));
    response.put('ended_at',TO_CHAR(SYS_EXTRACT_UTC(ended_at),'YYYY-MM-DD"T"HH24:MI:SS.FF3"Z"'));
    response.put('rows',JSON_ARRAY_T.parse(rows_json));
    response.put('row_count',response.get_array('rows').get_size());
    result := response.to_clob();
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE NOT IN (-942,-1031) THEN RAISE; END IF;
    response := JSON_OBJECT_T();
    response.put('status','ACCESS_UNAVAILABLE'); response.put('required_access','SELECT on SYS.V_$SQLSTATS');
    result := response.to_clob();
END;
/
SHOW ERRORS PROCEDURE DBA_TOP_SQL_TASK
DECLARE
    n NUMBER;
BEGIN
    SELECT COUNT(*) INTO n FROM USER_OBJECTS
    WHERE object_name='DBA_TOP_SQL_TASK' AND object_type='PROCEDURE' AND status='VALID';
    IF n<>1 THEN RAISE_APPLICATION_ERROR(-20110,'DBA_TOP_SQL_TASK did not compile'); END IF;
END;
/
