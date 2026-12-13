-- Run as the owner of the existing investigation package: @run/connect_top_sql.sql DB_ASSISTANT_FLOW
-- Patches the existing controller body. Keep the installation source under version control too.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET DEFINE ON
SET VERIFY OFF
SET SERVEROUTPUT ON
DECLARE
    package_name VARCHAR2(128) := DBMS_ASSERT.SIMPLE_SQL_NAME(UPPER('&1'));
    qualified_tool VARCHAR2(300) := DBMS_ASSERT.ENQUOTE_NAME(USER,FALSE)||'.DBA_TOP_SQL_TASK';
    original CLOB;
    candidate CLOB;
    count_valid NUMBER;
    diagnostic VARCHAR2(1000);
    PROCEDURE edit(old_text VARCHAR2, new_text VARCHAR2, expected PLS_INTEGER DEFAULT 1) IS
        pos PLS_INTEGER := 1;
        hits PLS_INTEGER := 0;
    BEGIN
        LOOP
            pos := DBMS_LOB.INSTR(candidate, old_text, pos);
            EXIT WHEN pos=0;
            hits := hits+1; pos := pos+LENGTH(old_text);
        END LOOP;
        IF hits<>expected THEN
            RAISE_APPLICATION_ERROR(-20112,'Unsupported package body. Review integration anchor: '||SUBSTR(old_text,1,95));
        END IF;
        candidate := REPLACE(candidate, old_text, new_text);
    END;
    PROCEDURE compile_body(body CLOB) IS
    BEGIN
        EXECUTE IMMEDIATE TO_CLOB('CREATE OR REPLACE ')||body;
        SELECT COUNT(*) INTO count_valid FROM USER_OBJECTS
        WHERE object_name=package_name AND object_type='PACKAGE BODY' AND status='VALID';
        IF count_valid<>1 THEN RAISE_APPLICATION_ERROR(-20113,'Invalid package body'); END IF;
    END;
BEGIN
    SELECT COUNT(*) INTO count_valid FROM USER_OBJECTS
    WHERE (object_name=package_name AND object_type='PACKAGE BODY' OR
           object_name='DBA_TOP_SQL_TASK' AND object_type='PROCEDURE') AND status='VALID';
    IF count_valid<>2 THEN RAISE_APPLICATION_ERROR(-20111,'Install the tool and verify the existing package body first'); END IF;
    DBMS_LOB.CREATETEMPORARY(original,TRUE);
    FOR line IN (SELECT text FROM USER_SOURCE WHERE name=package_name AND type='PACKAGE BODY' ORDER BY line) LOOP
        DBMS_LOB.WRITEAPPEND(original,LENGTH(line.text),line.text);
    END LOOP;
    IF DBMS_LOB.INSTR(original,'-- DB Assistant top_sql_60s v1')>0 THEN
        DBMS_OUTPUT.PUT_LINE('Top SQL integration is already installed'); RETURN;
    END IF;
    candidate := original;
    edit('    IF NOT final_ THEN p:=p||''search_docs also accepts',
         q'~    -- DB Assistant top_sql_60s v1
    p:=p||' For a question asking for the current top five SQL by elapsed time added over one minute, use the dedicated top_sql_60s action with no arguments exactly once. Do not substitute a cumulative query. Its two samples use the current PDB and instance. Once attempted, finish. For a follow-up explaining the prior ranking, finish with the previous top_sql_60s HISTORY evidence without sampling again. ';
    IF final_ THEN p:=p||' For top_sql_60s: list actual UTC sample times, rank, SQL ID, elapsed seconds added and executions added for every returned row. On pending approval, return PARTIAL and list the view, column, reason and real request ID for each pending decision. Do not invent observations. Compare the first row to other rows for a follow-up and cite the original observation. The elapsed/executions ratio is an interval estimate only; do not divide by zero or claim a root cause. ';END IF;
    IF NOT final_ THEN p:=p||'search_docs also accepts~');
    edit(q'~IN ('read_passages','query_dictionary')~',q'~IN ('read_passages','query_dictionary','top_sql_60s')~',3);
    edit(q'~IF e.get_string('tool')='query_dictionary' AND NVL(e.get_string('origin'),'CURRENT')~',
         q'~IF e.get_string('tool') IN ('query_dictionary','top_sql_60s') AND NVL(e.get_string('origin'),'CURRENT')~');
    edit('        safe_:=action_parallel(a,ids);',q'~        IF a.get_string('name')='top_sql_60s' THEN a:=JSON_OBJECT_T('{"name":"top_sql_60s"}'); END IF;
        safe_:=action_parallel(a,ids);~');
    edit(q'~        WHEN 'find_dictionary_objects' THEN arg_:=~',
         q'~        WHEN 'top_sql_60s' THEN
          IF t.get_number('deadline')-epoch<=65 THEN fail('INSUFFICIENT_SAMPLE_TIME'); END IF;
          begin_call('DBA_TOP_SQL_TASK');~'||qualified_tool||q'~(payload);
        WHEN 'find_dictionary_objects' THEN arg_:=~');
    edit(q'~o.put('data',JSON_OBJECT_T.parse(payload));o.put('status','SUCCEEDED');~',
         q'~IF n='top_sql_60s' AND JSON_OBJECT_T.parse(payload).get_string('status')<>'SUCCEEDED' THEN
        o.put('status','ERROR');o.put('error',payload);
      ELSE o.put('data',JSON_OBJECT_T.parse(payload));o.put('status','SUCCEEDED');END IF;~');
    BEGIN
        compile_body(candidate);
    EXCEPTION WHEN OTHERS THEN
        diagnostic := SQLERRM;
        FOR e IN (SELECT text FROM USER_ERRORS WHERE name=package_name AND type='PACKAGE BODY' ORDER BY sequence FETCH FIRST 1 ROW ONLY) LOOP
            diagnostic := SUBSTR(e.text,1,900);
        END LOOP;
        compile_body(original);
        RAISE_APPLICATION_ERROR(-20114,'Restored previous body after compile failure: '||diagnostic);
    END;
    DBMS_OUTPUT.PUT_LINE('Connected top_sql_60s in '||package_name);
END;
/
