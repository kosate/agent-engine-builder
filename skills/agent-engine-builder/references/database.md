# Database setup and execution

Use the application principal and connection named for the task. For generation, provide the SQL as an artifact. For execution, identify the intended service, PDB, principal, and whether the user wants an immediate run, a stored definition, or both. Registration persists a database object. Either execution path can call tools and model providers.

## Inspect the target connection

```sql
SELECT SYS_CONTEXT('USERENV','SERVICE_NAME') AS service_name,
       SYS_CONTEXT('USERENV','CON_NAME') AS pdb,
       SYS_CONTEXT('USERENV','SESSION_USER') AS principal,
       SYS_CONTEXT('USERENV','CURRENT_SCHEMA') AS current_schema
FROM dual;
```

Run Oracle's package and synonym queries for `DBMS_AI_AGENT` and `DBMS_VECTOR_CHAIN` in the target PDB. Resolve each name in the current schema first, then through a public synonym if needed. For any synonym used, check its target owner, object name, and database link. Confirm the resolved package owner, validity, and required overload. [Oracle package and synonym queries](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/database-setup-and-execution.html)

An empty metadata result may mean limited visibility. Check the release and RU with the DBA when catalog access is limited. Check the tool and provider path under the same execution principal. For external access verify the endpoint ACL, applicable grants and intended credential owner.

Use the following bind query for a tool or engine API. Bind the resolved owner, the procedure or function name, and the package name (SQL NULL for standalone). Group rows by `SUBPROGRAM_ID` and `OVERLOAD`. A function's return occupies position zero. For a procedure with no parameters, confirm its existence in `ALL_PROCEDURES`.

```sql
SELECT subprogram_id, overload, position, argument_name, in_out, data_type
FROM all_arguments
WHERE owner = :resolved_owner AND object_name = :routine_name
  AND (package_name = :package_name OR (package_name IS NULL AND :package_name IS NULL))
  AND data_level = 0
ORDER BY subprogram_id, sequence;
```

## Choose the model configuration

For an external provider, set the supported provider, model, endpoint, and database `credential_name`. Supply only the credential's name in the spec. Check tool-calling support with a harmless read and verify the actual arguments. A text-only reply tests a narrower capability. For a supported local OpenAI-compatible or Ollama endpoint reachable **from the database**, set `host` to `local` and omit `credential_name`. The two fields are mutually exclusive. For the model-free passthrough Flow skip provider setup. [LLM configuration and access](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/llm-configuration-and-access.html)

For example, this complete local model component can replace the Agent's inline `llm_config` once its model and network location are confirmed. `localhost` refers to the database host in this example.

```json
{
  "component_type": "DbmsVectorChainLlmConfig",
  "id": "local-model",
  "name": "Local model",
  "provider": "ollama",
  "host": "local",
  "url": "http://localhost:11434/api/chat",
  "model": "REPLACE_WITH_INSTALLED_MODEL"
}
```

### Set generation parameters for an Agent or LlmNode

Edit the `DbmsVectorChainLlmConfig` used by the Agent or `LlmNode`. If `llm_config` contains a `$component_ref`, edit the referenced component and check which other callers share it. Use `default_generation_parameters` when the task calls for a specific generation setting. Otherwise, omit it to use the provider and model defaults. Check which fields and values the selected model accepts. [Oracle LLM configuration fields](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/llm-configuration-and-access.html)

| Field in `default_generation_parameters` | When to set it |
|---|---|
| `max_tokens` | Cap generated tokens per model call. Allow enough room for a complete response or tool arguments. |
| `temperature` | Adjust how much responses vary. Lower values favor more consistent wording. |
| `top_p` | Use nucleus sampling to draw from tokens within a chosen cumulative probability. |
| `reasoning_effort` | Request a reasoning level supported by the specific model. |

For a short ticket summary with a 160-token output budget and a 45-second transfer timeout, add the following fields alongside `model` in the configuration.

```json
{
  "default_generation_parameters": {
    "max_tokens": 160
  },
  "transfer_timeout": 45
}
```

`transfer_timeout` is a nonnegative number of seconds for one provider request.

#### OCI Generative AI native chat parameters

For an `ocigenai` configuration using the native `/20231130/actions/chat` endpoint and the generic chat format, OCI groups provider-specific fields under `chatRequest`. Agent Engine documents `override_admin` as the switch for passing provider-specific generation parameters through (default `false`). The following fragment combines those two interfaces in an existing `DbmsVectorChainLlmConfig`. [Agent Engine LLM configuration](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/llm-configuration-and-access.html) · [DBMS_VECTOR_CHAIN OCI chat request examples](https://docs.oracle.com/en/database/oracle/oracle-database/26/vecse/utl_to_generate_text-dbms_vector_chain.html)

```json
{
  "override_admin": true,
  "default_generation_parameters": {
    "chatRequest": {
      "maxCompletionTokens": 1024,
      "reasoningEffort": "NONE"
    }
  }
}
```

Preserve the OCI field names and casing. The 1,024-token limit covers visible output and reasoning tokens together. The OCI generic chat schema lists `NONE` as a reasoning effort value. Verify that the target model accepts that value and that the target Agent Engine release forwards the nested fields when validating an execution. [OCI GenericChatRequest](https://docs.oracle.com/en-us/iaas/tools/python/latest/api/generative_ai_inference/models/oci.generative_ai_inference.models.GenericChatRequest.html)

## Execute the passthrough example

The SQLcl or SQL*Plus session below uses the complete Flow from [Authoring](authoring.md). Replace the marker inside `q'~...~'` with that JSON, and run setup followed by the desired operation. When delivering a runnable SQL file for a small generated spec, fill in the JSON yourself. For large inputs or specs, bind full CLOBs through the client driver. A single SQL literal has a byte limit even when wrapped in `TO_CLOB`.

```sql
SET DEFINE OFF
SET LONG 100000
VARIABLE spec CLOB
VARIABLE inputs CLOB
VARIABLE outputs CLOB
VARIABLE traces CLOB

BEGIN
  :spec := q'~PASTE_COMPLETE_FLOW_JSON_HERE~';
  :inputs := '[{"name":"text","value":"CASE-42"}]';
END;
/
```

**Immediate execution.** Run the supplied spec once. The returned CLOB should decode to `{"text":"CASE-42"}`. Compare the typed value exactly. The optional trace has its own output bind. [Execute an Agent](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/execute-an-agent.html)

```sql
BEGIN
  :outputs := DBMS_AI_AGENT.EXECUTE_IMMEDIATE(
      agent_spec => :spec, inputs => :inputs, traces => :traces);
END;
/
PRINT outputs
```

**Register for repeated use.** In the same setup, choose an unused name in the target schema in place of `EXAMPLE_ECHO_FLOW`. Run this block only when registration is requested. Record the name and the hash of the spec supplied to the database. Successful registration establishes database acceptance. [Create an Agent](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/create-an-agent.html) · [List and describe agents](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/list-and-describe-agents.html)

```sql
VARIABLE stored_name VARCHAR2(128)
BEGIN
  :stored_name := 'EXAMPLE_ECHO_FLOW';
  DBMS_AI_AGENT.CREATE_AGENT(agent_name => :stored_name, agent_spec => :spec);
END;
/
```

**Run the stored definition.** Use the confirmed database name and the same named inputs. A new client session must bind those values again. Each execution can repeat external effects.

```sql
BEGIN
  :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(
      agent_name => :stored_name, inputs => :inputs, traces => :traces);
END;
/
PRINT outputs
```

Keep the original Oracle error, the stage that produced it, and any documented error details available in the same session. Retrieve the full output and trace CLOBs when checking long or multibyte values. After a client timeout, determine the server-side outcome before retrying or cleaning up. Restrict trace access because traces may contain tool arguments or business data. [Tracing](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/tracing.html)
