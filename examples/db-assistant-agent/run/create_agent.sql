-- APP_USER, in the SQLcl session containing the complete :spec CLOB.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
    DBMS_AI_AGENT.CREATE_AGENT(agent_name => 'DB_ASSISTANT_AGENT', agent_spec => :spec);
END;
/
SELECT agent_name FROM SYS.USER_AI_AGENTS WHERE agent_name = 'DB_ASSISTANT_AGENT';
