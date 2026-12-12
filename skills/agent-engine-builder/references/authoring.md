# Authoring an Agent or Flow

Choose a top-level `Agent` when the model should decide which declared tool to call. Choose a top-level `Flow` when the caller specifies the sequence, branch, or repetition. Use an `AgentNode` when the model's decision is one step within such a Flow. Describe a deterministic list lookup as a Flow even if the business calls it an “agent.” Confirm a different top-level structure if the caller explicitly requires one. [Oracle Agent Spec patterns](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agent-spec-patterns.html) · [AgentNode](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agentnode.html)

## Example 1. Let a model choose a lookup

The caller supplies a question. The Agent can answer a general help request directly and must use a read-only tool for ticket status. The assumed signature is `APP_SUPPORT.TICKET_READ.GET_STATUS(P_TICKET_ID IN VARCHAR2, P_STATUS OUT VARCHAR2)`. Confirm it exists before execution. The endpoint, model, and credential name below are placeholders. Given “What is the status of T42?”, compare the actual argument `T42` and the reported status with a direct read under the same principal. [Define an Agent](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/define-an-agent.html)

```json
{
  "component_type": "Agent",
  "agentspec_version": "26.1.0",
  "id": "ticket-assistant",
  "name": "Ticket assistant",
  "inputs": [{"title": "question", "type": "string"}],
  "outputs": [{"title": "answer", "type": "string"}],
  "system_prompt": "Help with this request: {{question}}. For a status question use get_ticket_status with the supplied ticket ID. If the ID is missing, ask for it. Report only the returned status.",
  "llm_config": {
    "component_type": "DbmsVectorChainLlmConfig",
    "id": "ticket-model",
    "name": "Ticket model",
    "provider": "openai",
    "url": "https://example.invalid/v1/chat/completions",
    "model": "REPLACE_WITH_SUPPORTED_MODEL",
    "credential_name": "EXAMPLE_CREDENTIAL"
  },
  "tools": [{"$component_ref": "ticket-status"}],
  "$referenced_components": {
    "ticket-status": {
      "component_type": "BuiltinTool",
      "id": "ticket-status",
      "name": "get_ticket_status",
      "description": "Read the current status for one ticket ID.",
      "inputs": [{"title": "P_TICKET_ID", "type": "string"}],
      "outputs": [{"title": "P_STATUS", "type": "string"}],
      "executor_name": "Oracle In-DB Agent Executor",
      "tool_type": "plsql_exec",
      "configuration": {
        "schema_name": "APP_SUPPORT",
        "package_name": "TICKET_READ",
        "procedure_name": "GET_STATUS"
      }
    }
  }
}
```

## Example 2. Return a string unchanged

This complete Flow needs only the database engine. The caller supplies `text`. The control edge selects the terminal node, and the data edge carries the input to it. For the input value `CASE-42` the expected result object is `{"text":"CASE-42"}`. Use this example to isolate Flow wiring and the execution API before adding a tool or provider. [StartNode](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/startnode.html) · [EndNode](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/endnode.html)

```json
{
  "component_type": "Flow",
  "agentspec_version": "26.1.0",
  "id": "echo-flow",
  "name": "Echo text",
  "inputs": [{"title": "text", "type": "string"}],
  "outputs": [{"title": "text", "type": "string"}],
  "start_node": {"$component_ref": "entry"},
  "nodes": [{"$component_ref": "entry"}, {"$component_ref": "return"}],
  "control_flow_connections": [
    {
      "component_type": "ControlFlowEdge", "id": "next-step", "name": "Next step",
      "from_node": {"$component_ref": "entry"}, "from_branch": "next",
      "to_node": {"$component_ref": "return"}
    }
  ],
  "data_flow_connections": [
    {
      "component_type": "DataFlowEdge", "id": "copy-text", "name": "Copy text",
      "source_node": {"$component_ref": "entry"}, "source_output": "text",
      "destination_node": {"$component_ref": "return"}, "destination_input": "text"
    }
  ],
  "$referenced_components": {
    "entry": {
      "component_type": "StartNode", "id": "entry", "name": "Entry",
      "inputs": [{"title": "text", "type": "string"}],
      "outputs": [{"title": "text", "type": "string"}], "branches": ["next"]
    },
    "return": {
      "component_type": "EndNode", "id": "return", "name": "Return",
      "inputs": [{"title": "text", "type": "string"}],
      "outputs": [{"title": "text", "type": "string"}], "branches": [], "branch_name": "next"
    }
  }
}
```

## Contracts to check before delivery

Resolve each `$component_ref` to the matching dictionary key and component ID in its reference scope. Use exact port titles and match prompt variables to declared input titles. Follow control paths and data edges separately. On each reachable path, including first entry into a cycle, every required input needs a compatible producer or a documented default. Check the input and output types at child boundaries, array item types, required object properties, and terminal outputs. [Component construction checks](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/component-construction-checks.html)

For a `BuiltinTool` with `tool_type` set to `plsql_exec`, identify the procedure, its owner and its package when applicable. For a standalone procedure, omit the package and verify the standalone signature. Match `IN` parameters to input ports, `OUT` to output ports, and `IN OUT` to **both** under the same name. A caller may use a friendlier name and map it to the exact procedure port. Check the overload and the application user's execute privilege.

When a `ToolNode` invokes the tool, match the node's graph-facing inputs and outputs to the tool's declared ports. For a tool that changes data, identify where the application or procedure enforces authorization and any business confirmation before making the change. [ToolNode](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/toolnode.html)

| PL/SQL parameter | Compatible Agent Spec types |
|---|---|
| `VARCHAR2` | `string` |
| `NUMBER` | `number`, `integer`, `boolean` |
| `CLOB` | `string`, `object`, `array` |
| `BOOLEAN` | `boolean` |

[Oracle's PL/SQL type mappings for Agent Spec tools](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/component-construction-checks.html)

A nullable `anyOf` can contain one compatible non-null type and `null`. Multiple non-null alternatives cannot bind to one PL/SQL parameter. Keep the object's properties or array's items in the schema and test their real serialization. Example: for `P_DOC IN OUT CLOB` carrying a JSON object, declare `P_DOC` as an object on both sides. [Define Tools and Built-In Tool Types](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/define-tools-and-built-in-tool-types.html)
