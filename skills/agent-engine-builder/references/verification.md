# Reviewing a spec and reporting evidence

For an existing file, including an Oracle AI Agent Factory export, identify the JSON document intended for `DBMS_AI_AGENT` and its declared version. Preserve the original bytes. Record the source, SHA-256, target release, and unresolved external dependencies. For proposed changes, give the component ID or JSON path, observed problem, effect, and smallest correction. A review can end with these findings. If a revision or execution is requested, distinguish structural fixes from environment substitutions and record the hash of the exact artifact used. [Oracle Agent Engine Builder](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/oracle-agent-engine-builder-skill.html)

## Review the contract

1. Parse the JSON. Confirm a supported top-level Agent or Flow and the database release's accepted version, fields and component types.
2. Resolve IDs in their documented scope. Trace ports, control branches, first entry into cycles, and every reachable exit. Check a child executable against its wrapper. Cite a broken edge precisely, for example `data_flow_connections[0].destination_input`.
3. For each PL/SQL tool, check schema and procedure, package if applicable, parameter names, modes and supported types. A missing connection leaves actual object visibility unverified. Check provider mode and fields only for model-using components. Use [authoring contracts](authoring.md) and [database setup](database.md).
4. Follow each requested business output back to a data source or tool result. An answer with plausible wording can still contain the wrong status. For a live tool call, compare complete arguments and values to a direct control with the same inputs.
5. Record the result at each stage. Use `PASS` or `FAIL` with evidence, `NOT_RUN` for a test that was not executed, and `N/A` when a stage falls outside the chosen execution form. For inconclusive runs, identify the last confirmed stage and leave the outcome unknown.

| Stage | Evidence to record |
|---|---|
| JSON parse | File or artifact hash and parser result. |
| Static contract | Target release, components and ports inspected, plus unresolved findings. |
| Database acceptance | Stored path: actual `CREATE_AGENT` result and registered name. Immediate path: acceptance during the actual `EXECUTE_IMMEDIATE` invocation. Registration is `N/A` for that path. |
| Runtime execution | Service/PDB, principal, inputs, model/provider if used, actual return or error, and trace when collected. |
| Business assertions | Independent expected and actual typed values, relevant tool arguments, and disposition of any semantic review. |

If only the passthrough example has been parsed and inspected, report those two stages and mark database acceptance, runtime execution and business assertions `NOT_RUN`. If a named registration succeeds and no execution was requested, mark acceptance `PASS` and runtime and business checks `NOT_RUN`. Preserve meaningful type differences such as JSON `null` versus the string `"null"`.

## Cases worth exercising

| Case | Expected observation |
|---|---|
| Broken Factory export reference | A finding identifies the reference, its scope, and the missing target. The original hash still matches. |
| Valid bindings | Accept an `IN OUT` name on both sides, `CLOB` bound to an object or array, and a supported local model without a credential. Check actual binding under the intended account if execution is requested. |
| Model-free passthrough | Input `CASE-42` returns the same string through `text`. No provider call is needed. |
| Agent using a read-only tool | For a known record, verify tool selection, the full identifier and the returned value against the direct lookup. Review the final prose separately. |
| Parallel or repeated work | With duplicate input IDs, verify positions and results. When a loop exhausts its budget, verify the terminal reason and that no extra call occurred. |
| Conversation and recovery | Capture both turns, their order and final status. For a replayed write, verify the number of actual side effects. |

Start with the smallest case that isolates the failure. A passthrough exercises wiring, a direct tool call checks binding, and a representative provider call checks credentials, network and model behavior. Preserve the original failure when comparing a corrected run. [Oracle component construction checks](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/component-construction-checks.html)

## Recorded database runs

On 2026-12-11, Oracle AI Database 23.26.4.1.0 executed both model-free examples through `DBMS_AI_AGENT.EXECUTE_IMMEDIATE`. Each returned CLOB was read in full and parsed as JSON. The SHA-256 below covers the exact UTF-8 bytes inside the Markdown JSON fence, including its final LF. Each digest matched the spec bound in the execution session. These results apply to those revisions.

| Executed example | Typed output check | Spec SHA-256 |
|---|---|---|
| [Single string](authoring.md), `echo-flow` | PASS. The sole member was `text` with the string value `CASE-42`. | `674e4b295890fec43ad92b8379f4caa7436be9558d470d85a33b3c981ed05675` |
| [Parallel batch](patterns.md), `positioned-orders` | PASS. Exactly three objects matched the integer positions and string IDs (1 → A100, 2 → A200, 3 → A100). The assertion accepted any collection order. | `46758e364f1bfd04c6c4dc1bf06b75064f861c620156672805353899301cf5cc` |
