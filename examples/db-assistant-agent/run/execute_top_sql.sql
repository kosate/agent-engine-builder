-- APP_USER: @run/execute_top_sql.sql <existing_stored_agent_name>
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET DEFINE ON
SET LONG 1000000
VARIABLE top_agent VARCHAR2(128)
VARIABLE top_request_id VARCHAR2(32)
VARIABLE top_result CLOB
DECLARE
    request_json VARCHAR2(4000);
    progress_json VARCHAR2(4000);
    inputs CLOB;
    outputs CLOB;
    traces CLOB;
BEGIN
    :top_agent := UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME('&1'));
    :top_request_id := LOWER(RAWTOHEX(SYS_GUID()));
    SELECT JSON_OBJECT('question' VALUE
        'Our application screens feel slow. Over the next minute, show the five SQL statements with the largest increase in elapsed time and how many times each ran.')
    INTO request_json FROM dual;
    SELECT JSON_OBJECT('request_id' VALUE :top_request_id, 'enabled' VALUE 'false' FORMAT JSON)
    INTO progress_json FROM dual;
    SELECT JSON_ARRAY(JSON_OBJECT('name' VALUE 'request','value' VALUE request_json),
                      JSON_OBJECT('name' VALUE 'progress_context','value' VALUE progress_json) RETURNING CLOB)
    INTO inputs FROM dual;
    outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name=>:top_agent,inputs=>inputs,traces=>traces);
    SELECT JSON_VALUE(outputs,'$.result' RETURNING CLOB ERROR ON ERROR ERROR ON EMPTY)
    INTO :top_result FROM dual;
END;
/
SELECT :top_result AS result FROM dual;
