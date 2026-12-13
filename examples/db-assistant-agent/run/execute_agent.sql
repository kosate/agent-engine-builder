-- APP_USER. Edit the question here; rerun this file after a review.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET DEFINE OFF
SET LONG 1000000
VARIABLE outputs CLOB
VARIABLE traces CLOB
DECLARE
    question_json VARCHAR2(4000);
    inputs CLOB;
BEGIN
    SELECT JSON_OBJECT('question' VALUE 'What are the wait classes of sessions currently blocked on locks?')
    INTO question_json FROM dual;
    SELECT JSON_ARRAY(JSON_OBJECT('name' VALUE 'request', 'value' VALUE question_json) RETURNING CLOB)
    INTO inputs FROM dual;
    :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(
        agent_name => 'DB_ASSISTANT_AGENT', inputs => inputs, traces => :traces);
END;
/
SELECT JSON_VALUE(:outputs, '$.result' RETURNING CLOB ERROR ON ERROR ERROR ON EMPTY) AS result FROM dual;
