-- In the same SQLcl session, after a successful execute_top_sql.sql:
-- @run/explain_top_sql.sql <deployment_conversation_target_id>
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET DEFINE ON
SET LONG 1000000
VARIABLE top_followup CLOB
DECLARE
    prior_result JSON_OBJECT_T := JSON_OBJECT_T.parse(:top_result);
    queries JSON_ARRAY_T := prior_result.get_array('executed_queries');
    evidence JSON_OBJECT_T;
    measurement JSON_OBJECT_T;
    matches JSON_ARRAY_T := JSON_ARRAY_T();
    turn JSON_OBJECT_T := JSON_OBJECT_T();
    turns JSON_ARRAY_T := JSON_ARRAY_T();
    ctx JSON_OBJECT_T := JSON_OBJECT_T();
    request_doc JSON_OBJECT_T := JSON_OBJECT_T();
    request_text CLOB;
    inputs CLOB;
    outputs CLOB;
    traces CLOB;
BEGIN
    IF prior_result.get_string('status') <> 'SUCCEEDED' OR queries IS NULL THEN
        RAISE_APPLICATION_ERROR(-20115,'Run the approved Top SQL measurement first');
    END IF;
    FOR i IN 0..queries.get_size()-1 LOOP
        evidence := TREAT(queries.get(i) AS JSON_OBJECT_T);
        IF evidence.get_string('tool')='top_sql_60s' AND evidence.get_string('status')='SUCCEEDED' THEN
            matches.append(evidence);
            measurement := evidence.get_object('data');
            turn.put('observed_at',measurement.get_string('ended_at'));
        END IF;
    END LOOP;
    IF matches.get_size()<>1 OR measurement IS NULL OR measurement.get_number('row_count')=0 THEN
        RAISE_APPLICATION_ERROR(-20115,'The previous measurement has no first-ranked SQL');
    END IF;
    turn.put('request_id',:top_request_id);
    turn.put('executed_queries',matches); turns.append(turn);
    ctx.put('target_id','&1'); ctx.put('turns',turns);
    request_doc.put('conversation_context',ctx);
    request_doc.put('question','In that earlier measurement, was the top-ranked statement executed frequently or expensive per execution? Compare it with the other observed rows.');
    request_text := request_doc.to_clob();
    SELECT JSON_ARRAY(JSON_OBJECT('name' VALUE 'request','value' VALUE request_text RETURNING CLOB) RETURNING CLOB)
    INTO inputs FROM dual;
    outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name=>:top_agent,inputs=>inputs,traces=>traces);
    SELECT JSON_VALUE(outputs,'$.result' RETURNING CLOB ERROR ON ERROR ERROR ON EMPTY)
    INTO :top_followup FROM dual;
END;
/
SELECT :top_followup AS result FROM dual;
