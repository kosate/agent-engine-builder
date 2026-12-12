---
name: agent-engine-builder
description: Design, review, generate, and run Agent Spec JSON for Oracle AI Database Agent Engine through DBMS_AI_AGENT. Use for standalone Agents, orchestrated Flows, compatible Oracle AI Agent Factory exports, and diagnosing spec or execution failures.
---

# Agent Engine Builder

Use the database release's documented Agent Spec subset. The examples target **26.1.0**. Check the target release before choosing a different version or a component from the general Agent Spec SDK. Answer in the user's language. This skill concerns the `DBMS_AI_AGENT` execution interface. Select AI Agent teams use a separate API. [Database Agent Engine overview](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/overview.html)

## Choose the deliverable

| Request | Action and result |
|---|---|
| Design | Identify the caller, inputs, expected outputs, and tool authority. Recommend an Agent or a Flow and explain the choice in terms of the task. |
| Review | Inspect the supplied JSON, including a Factory export targeting this runtime. Return findings with component IDs or JSON paths, their effects, and proposed corrections. Preserve the original. |
| Generate | Deliver a complete Agent Spec and any requested SQL. Write `.json` or `.sql` files when requested. Identify example values the caller must replace and give a representative input and expected result. |
| Run or diagnose | Use the designated SQLcl, SQL*Plus, or database connector and application account. Establish which operation the user wants and its effects. Record database acceptance, actual execution, and business assertions separately. |

Reuse details the user already supplied. Clarify a missing choice only when it changes the result, such as whether the caller needs a named stored definition or a workflow that waits for another message. A design or review request can be completed in the conversation. A generation request can be completed offline.

## Read for the task

- Use [Agent and Flow authoring](references/authoring.md) for complete examples, port contracts, and PL/SQL tool binding.
- Use [Flow patterns](references/patterns.md) for branching, lists, parallelism, evidence selection, budgets, and optional progress reporting.
- Use [Database setup and execution](references/database.md) for provider configuration, LLM generation parameters, request timeouts, preflight, immediate execution, and named registration.
- Use [Conversations and recovery](references/conversations-and-recovery.md) when a user can reply later or an interrupted execution must be recovered.
- Use [Verification](references/verification.md) for an existing spec, a Factory export, or an execution verdict. Follow the output values through to the caller's expected result.

For an earlier generated project, take its `build/agent-spec.json` and the applicable tool signatures or SQL as review inputs. Keep that project's independent runtime and its original files. Write a revised spec separately when requested.

## Source and license

This project adapts Oracle's `oracle-agent-engine-builder` skill and its authoring, database, and recovery guidance. Project additions include the ticket lookup Agent, model-free Flows, SQL and OCI examples, and verification guidance. The skill and these additions are distributed under UPL 1.0. [Oracle source at ee12fa7](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine) · [License and upstream copyright notice](LICENSE.md)

The earlier adaptation included the following additional copyright notice.

Copyright (c) 2026 Oracle and/or its affiliates.
