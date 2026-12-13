# DB Assistant Agent

English | [한국어](README.ko.md)

DB Assistant is a Flow that answers questions using observations from the Oracle data dictionary and passages from documentation. When investigating a lock wait, for example, it can report which sessions are waiting and cite the passage that explains the wait. This example includes the table definitions, SQL to load the document collection, and the Agent Spec that connects the tools and model.

## Watch the Top SQL investigation

[![Five SQL statements ranked by elapsed time added during one minute, with execution counts.](demo/top-sql.en.png)](demo/top-sql.en.mp4)

The runtime user types a question in SQLcl, calls the stored Agent `DB_ASSISTANT_V1` directly, and inspects the response with `PRINT outputs`. Each DBA approval is followed by a retry. The follow-up cites the measured rows. The replay shows response excerpts and aliases SQL IDs as A–E. [Play the 35-second silent MP4](demo/top-sql.en.mp4) · [Run it with SQLcl](#investigate-slow-application-screens-with-the-existing-agent) · [Scene and verified values](demo/sqlcl-replay/REHEARSAL.md)

## Workflow

The investigation loop returns to the OCI model when it needs more evidence. After drafting an answer, the Flow can revise it once. The full graph below also shows early stops and default branches.

```mermaid
flowchart TD
    prep["Prepare request"] --> step{"Next investigation step"}
    step -->|DECIDE| plan["OCI model plans the investigation"]
    plan --> batch{"Dispatch tasks"}
    batch -->|SINGLE| one["Run one task and merge its result"]
    batch -->|PAIR| two["Run two workers in parallel and merge results"]
    one --> batch
    two --> batch
    batch -->|DONE / default| step
    step -->|WRITE| write["Write answer"]
    write --> check{"Verify answer"}
    check -->|DONE| output["Return result"]
    check -->|REPAIR| repair["Revise and check once"]
    repair --> output
```

### Tools called by the Flow

The Agent Spec binds 13 tool nodes to nine distinct `plsql_exec` procedures in `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW`. The `decide` node calls the OCI model through an `LlmNode`. A dash in the table means the tool declares no port in that direction.

| Procedure | Role | Calling nodes | Inputs | Outputs |
|---|---|---|---|---|
| `LOOP_PREPARE` | Initialize the investigation and select the first branch. | `prepare` | `request`, `progress_context` | `decision`, `result` |
| `LOOP_INPUT` | Choose the next step and supply its prompt or a terminal result. | `input` | — | `prompt`, `decision`, `result` |
| `LOOP_PLAN` | Read the model response and prepare the investigation plan. | `collect` | `response` | — |
| `LOOP_DISPATCH` | Select the next batch and supply its tasks. | `dispatch` | — | `task1`, `task2`, `decision` |
| `RUN_TASK` | Execute one investigation task, including the one-minute Top SQL measurement, and return its result. | `single`, `db-assistant-worker-1--execute`, `db-assistant-worker-2--execute` | `task` | `result` |
| `LOOP_MERGE_ONE` | Merge the result of a single task. | `merge-single` | `result1` | — |
| `LOOP_MERGE` | Merge the two parallel results. | `merge-pair` | `result1`, `result2` | — |
| `LOOP_WRITE` | Write the first answer or revise it using the supplied prompt. | `write`, `repair` | `prompt` | `response` |
| `LOOP_FINISH` | Check the response and supply the result or a repair prompt. | `verify`, `finish` | `response` | `prompt`, `decision`, `result` |

<details>
<summary>Full control flow for the parent and both workers</summary>

Arrows are control-flow edges. Unlabeled arrows follow `next`. Node labels start with the local ID, obtained by removing the enclosing Flow ID and `--`.

#### Parent Flow `db-assistant-v1`

```mermaid
flowchart TD
    n_start(["start"])
    n_prepare["prepare · LOOP_PREPARE"]
    n_initial{"initial"}
    n_initial_stop(["initial-stop"])
    n_initial_error(["initial-error"])
    n_input["input · LOOP_INPUT"]
    n_mode{"mode"}
    n_stop(["stop"])
    n_mode_error(["mode-error"])
    n_decide["decide · OCI LlmNode"]
    n_collect["collect · LOOP_PLAN"]
    n_dispatch["dispatch · LOOP_DISPATCH"]
    n_batch_mode{"batch-mode"}
    n_single["single · RUN_TASK"]
    n_merge_single["merge-single · LOOP_MERGE_ONE"]
    n_parallel["parallel · ParallelFlowNode"]
    n_merge_pair["merge-pair · LOOP_MERGE"]
    n_write["write · LOOP_WRITE"]
    n_verify["verify · LOOP_FINISH"]
    n_verified{"verified"}
    n_done(["done"])
    n_invalid(["invalid"])
    n_repair["repair · LOOP_WRITE"]
    n_finish["finish · LOOP_FINISH"]
    n_repaired(["repaired"])
    n_start --> n_prepare
    n_prepare --> n_initial
    n_initial -->|STOP| n_initial_stop
    n_initial -->|default| n_initial_error
    n_initial -->|READY| n_input
    n_input --> n_mode
    n_mode -->|STOP| n_stop
    n_mode -->|default| n_mode_error
    n_mode -->|DECIDE| n_decide
    n_decide --> n_collect
    n_collect --> n_dispatch
    n_dispatch --> n_batch_mode
    n_batch_mode -->|DONE| n_input
    n_batch_mode -->|default| n_input
    n_batch_mode -->|SINGLE| n_single
    n_single --> n_merge_single
    n_merge_single --> n_dispatch
    n_batch_mode -->|PAIR| n_parallel
    n_parallel --> n_merge_pair
    n_merge_pair --> n_dispatch
    n_mode -->|WRITE| n_write
    n_write --> n_verify
    n_verify --> n_verified
    n_verified -->|DONE| n_done
    n_verified -->|default| n_invalid
    n_verified -->|REPAIR| n_repair
    n_repair --> n_finish
    n_finish --> n_repaired
```

#### Parallel worker `db-assistant-worker-1`

The worker passes `task1` to the `task` port of `RUN_TASK` and exposes its `result` as `result1`.

```mermaid
flowchart LR
    n_start(["start"])
    n_execute["execute · RUN_TASK"]
    n_end(["end"])
    n_start --> n_execute
    n_execute --> n_end
```

#### Parallel worker `db-assistant-worker-2`

The worker passes `task2` to the `task` port of `RUN_TASK` and exposes its `result` as `result2`.

```mermaid
flowchart LR
    n_start(["start"])
    n_execute["execute · RUN_TASK"]
    n_end(["end"])
    n_start --> n_execute
    n_execute --> n_end
```

</details>

## Example files

| Location | Contents |
|---|---|
| [schema/](schema/) | Installation, snapshot, dictionary, progress, and inspection tables, plus column requests and their review procedures |
| [run/](run/) | Column approval, lock-wait and Top SQL tools for `RUN_TASK`, and SQLcl registration and execution examples |
| [knowledge/](knowledge/) | Document chunk table, load scripts, and a maintenance tool that regenerates SQL from a pinned commit |
| [spec/agent-spec.json](spec/agent-spec.json) | Agent Spec 26.1.0 Flow with display name `db-assistant-agent` and graph ID `db-assistant-v1` |

## Installation and runtime privileges

Use two accounts in the target PDB. Replace `YOUR_TOOL_SCHEMA` in the Agent Spec and SQL with the schema that owns the tables and tool package. Replace `APP_USER` in the SQL with the account that invokes the Flow.

| Account | Task | Required access |
|---|---|---|
| `YOUR_TOOL_SCHEMA` (installer) | Create tables and load the supplied documents into its own schema | `CREATE SESSION`, `CREATE TABLE`, and quota on the target tablespace. |
| `YOUR_TOOL_SCHEMA` (package owner) | Install your implementation of `DB_ASSISTANT_FLOW` | `CREATE PROCEDURE` and direct grants on the external objects the package references at compile time. |
| `APP_USER` (runtime) | Connect, invoke the Flow, and call its tools | `CREATE SESSION` and `EXECUTE` on both `DBMS_AI_AGENT` and `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW`. For the supplied OCI model configuration, this account also needs access to the named database credential and a network ACL permitting outbound access to the model endpoint. |

After installing the package, its owner grants access to the runtime account. [Oracle PL/SQL tool requirements](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agent-building-blocks/define-tools-and-built-in-tool-types.html) · [Model credentials and network access](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/agent-building-blocks/llm-configuration-and-access.html)

```sql
GRANT EXECUTE ON YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW TO APP_USER;
```

### Data dictionary access

Record each permitted view's object ID in `DBA_DICT_OBJECTS` and its allowed columns in `DBA_DICT_COLUMNS`. These tables define what the tool may query. Oracle also checks the privileges of the account issuing the query.

For example, a lock investigation may need `V$SESSION`. If the lookup runs with the privileges of `APP_USER` under `AUTHID CURRENT_USER`, an administrator with grant authority on the SYS view runs the following statement in the target PDB.

```sql
GRANT SELECT ON SYS.V_$SESSION TO APP_USER;
```

Grant `SELECT` directly on each required view. Consider `SELECT_CATALOG_ROLE` only for callers that need broader catalog access. If the lookup runs under `AUTHID DEFINER`, grant the view privilege directly to the lookup package owner. Check the deployed package for its rights model. [Oracle catalog privileges](https://docs.oracle.com/en/database/oracle/oracle-database/26/dbseg/managing-system-privileges.html) · [Invoker’s and definer’s rights](https://docs.oracle.com/en/database/oracle/oracle-database/26/lnpls/invokers-rights-and-definers-rights-authid-property.html)

For the invoker’s-rights example, connect as `APP_USER` and check access to the view.

```sql
SELECT sid FROM v$session WHERE 1=0;
```

A successful query returns zero rows and confirms direct SQL access from this session. Once the package and Flow are deployed, use the same account to ask about current lock waits and verify that the tool queries the permitted view.

## Create the tables and load the documents with SQLcl

Start SQLcl in this example directory and connect to Oracle AI Database 26ai as `YOUR_TOOL_SCHEMA`. Use an empty schema for the first installation. All load scripts are included, so this step requires only SQLcl and the database connection.

```sql
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@schema/01_core_tables.sql
@schema/02_progress_tables.sql
@schema/03_inspection_tables.sql
@knowledge/01_snapshot.sql
@knowledge/02_load_chunks.sql
```

Run the three schema scripts once. The `01_snapshot.sql` script creates a chunk table for the pinned commit and records the snapshot in `DBA_SNAPSHOTS`. The `02_load_chunks.sql` script loads 21 topic files using relative paths. Each row stores the source path, heading, line range, source URL, passage, and search text. A SQL error rolls back the current load transaction. Rerunning the loader for the same `BUILDING` snapshot stores each chunk ID only once.

The first query should return 192 documents and 4,430 chunks for the included snapshot. The second retrieves the passages on wait events in source order.

```sql
SELECT COUNT(DISTINCT source_path) AS documents, COUNT(*) AS chunks
FROM DBAC_014CDB29F12DFA6A;

SELECT source_path, line_start, line_end, source_url, body
FROM DBAC_014CDB29F12DFA6A
WHERE source_path = 'db/performance/wait-events.md'
ORDER BY line_start;
```

To enable document search in DB Assistant, configure and verify a Hybrid Vector Index, set the snapshot to `READY`, and point `DBA_SETTINGS.active_snapshot` to it.

## Read the Agent Spec

The top-level Flow has 25 nodes. Its `request` input is a string containing a JSON question object, such as `{"question":"How can I check for lock waits?"}`. The `progress_context` input is a string that defaults to `"{}"`. The Flow plans the investigation, gathers evidence from tools invoked individually or in parallel, and returns its answer in the `result` string.

Before registering the Flow, implement the nine procedures from the tool table in `YOUR_TOOL_SCHEMA.DB_ASSISTANT_FLOW`. For an existing deployment using `DBA_FLOW`, make the procedures available under the new package name and check its grants and package dependencies before switching specs. These include `DBA_GUARD` for dictionary access, as well as the document search, passage retrieval, progress, and inspection packages. Replace `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`, and the `example.invalid` URL with your environment's settings.

## Approve dictionary columns

Run these scripts in SQLcl as the tool-schema owner. For an existing installation with the three schema scripts already applied, start at `04_dictionary_requests.sql`. The reviewer must be able to see the requested SYS views and columns in `ALL_OBJECTS` and `ALL_TAB_COLUMNS` in the target PDB.

```sql
@schema/04_dictionary_requests.sql
@run/install_lock_task.sql
@run/propose_lock_columns.sql
```

The last script proposes six columns of `V$SESSION` for lock investigations. Review the source and reason for each row, then run the block below for each column you approve. To decline a request, use `REJECTED` with the reason. The procedure records the reviewer and decision. Approval resolves the current object ID, column position and type, and records both `V$SESSION` and `V_$SESSION` as aliases. Approving a column and granting Oracle access to the view are separate operations.

```sql
SELECT request_id, object_name, column_name, reason, source_ref
FROM DBA_DICT_REQUESTS WHERE status = 'PENDING' ORDER BY request_id;

SET DEFINE ON
ACCEPT review_id NUMBER PROMPT 'Request ID: '
EXEC DBA_DICT_REVIEW(&review_id, 'APPROVED', 'Reviewed source and column')
COMMIT;
UNDEFINE review_id
```

The owner grants the runtime account access to the request procedure and the sample lock task. The review procedure and catalog writes belong to the owner.

```sql
GRANT EXECUTE ON DBA_DICT_REQUEST TO APP_USER;
GRANT EXECUTE ON DBA_DICT_LOCK_TASK TO APP_USER;
```

### Connect the approval check to RUN_TASK

Add `lock_wait_classes` to the actions the controller can select. When it reads a passage that identifies `V$SESSION.WAIT_CLASS`, carry the passage URL into the dispatched task. The bundled snapshot includes such a passage at chunk `d51c4938570c481c7f5b28c5`. Inside the corresponding `RUN_TASK` branch, use local CLOBs for the tool input and output.

```sql
SELECT JSON_OBJECT('source_ref' VALUE passage_source_url RETURNING CLOB)
INTO lock_input FROM dual;
DBA_DICT_LOCK_TASK(lock_input, lock_result);
```

Return `lock_result` in the format your merge procedures expect. The tested implementation copied the task’s `request_id`, `batch_id`, and `action_id` into the worker response. It put successful rows in `data` and passed the complete approval payload through `error` so the writer could report the pending column and its approval request ID. The task’s `request_id` identifies a Flow execution. Each `requests[].request_id` identifies a column review.

The sample task checks every projected and filtered column before running a fixed query under the caller’s privileges. For other dictionary queries, use `DBA_DICT_REQUEST(view, column, reason, source_ref, request_id, status, object_id, decision_note)` for each reference identified by your SQL guard. Proceed through the guard only when every status is `REGISTERED` and the object IDs match. [Request and review procedures](schema/04_dictionary_requests.sql) · [Lock task implementation](run/install_lock_task.sql)

- **Missing column.** The task returns `PARTIAL` with the source and a request ID per missing column. Preserve those IDs and document evidence through merge and answer writing. Tell the caller which observation is pending. Parallel workers proposing the same column receive the same ID.
- **After review.** A repeat question uses newly approved columns. A rejected column returns the original ID, `REJECTED`, and the reviewer’s reason. A missing or invisible column cannot be approved. If Oracle denies the lookup, the task returns `ACCESS_UNAVAILABLE`. A successful query with no current enqueue lock waits returns `SUCCEEDED` and an empty `rows` array.

## Register and execute the DB Assistant

Complete the tool package, connect the approval branch, enable document search, and configure OCI access before running the full Flow. From the example directory, copy `spec/agent-spec.json` to a local working file. In that copy replace every `YOUR_TOOL_SCHEMA`, the endpoint URL, `YOUR_OCI_MODEL`, and `YOUR_OCI_CREDENTIAL` with deployment values. Use the credential name stored in the database.

Generate a SQLcl bind file from the configured JSON using jq. It assembles the full spec as a temporary CLOB in small SQL literals.

```sh
jq -j -f run/bind_spec.jq configured-spec.json > bind_spec.sql
```

After jq succeeds, connect as `APP_USER` and run the following in one SQLcl session. The registration script calls `DBMS_AI_AGENT.CREATE_AGENT` once and confirms the stored name `DB_ASSISTANT_AGENT` in `SYS.USER_AI_AGENTS`. If that name is in use, choose an unused name in both the registration and execution scripts. [Registration SQL](run/create_agent.sql) · [Oracle CREATE_AGENT](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/create-and-manage-agents/create-an-agent.html)

```sql
@bind_spec.sql
@run/create_agent.sql
@run/execute_agent.sql
```

The execution script calls `DBMS_AI_AGENT.EXECUTE_AGENT` with the stored name and the question “What are the wait classes of sessions currently blocked on locks?” Its named input `request` contains a serialized JSON question, and it prints the Flow’s `result` from the returned CLOB. With the six starter columns approved, a lookup for `WAIT_CLASS` returns an approval request. After the owner approves it and the runtime account can read the view, rerun **only** `@run/execute_agent.sql` as `APP_USER`. [Execution SQL](run/execute_agent.sql)

### Verified on Oracle AI Database 23.26.4.1.0

[Watch the lock-wait column approval example (30-second MP4).](demo/column-approval.en.mp4)

On 2026-12-12, the runtime account registered the complete example Flow with `CREATE_AGENT` and ran it by name with `EXECUTE_AGENT`. The test used OCI Generative AI, the active 4,430-chunk snapshot, and a temporary adapter for the deployment’s nine business procedures. The tool owner lacked visibility into the target view’s column metadata, so a DBA ran the review procedure’s SQL in an anonymous block against a separate test catalog.

| Question or condition | Verified result |
| --- | --- |
| Current DB version and meaning of wait class | The Flow cited a dictionary query that returned `23.26.4.1.0` and a passage from `db/performance/wait-events.md`, lines 3–24. Direct SQL confirmed both the version and the cited chunk. |
| Lock question with only the six starter columns approved | `PARTIAL`. The answer identified `WAIT_CLASS` and its pending request ID. The stored request linked to the passage the Flow had read. |
| Same question after approving `WAIT_CLASS` | The same stored Agent returned `SUCCEEDED`. Its empty result matched a direct query for current enqueue lock waits. |
| Same question while one session waited on a test row lock | `SUCCEEDED` with one row in wait class `Application`. Direct queries immediately before and after the run confirmed the same session and wait class. |

Separate database tests confirmed that concurrent requests for one column shared an ID and that a caller without view access received `ACCESS_UNAVAILABLE`.

## Investigate slow application screens with the existing Agent

**“Our application screens feel slow. Over the next minute, which five SQL statements added the most elapsed time, and how many times did each run?”** The existing investigation controller selects `top_sql_60s` and dispatches it through `RUN_TASK` as one serial action. All calls use the same stored Agent, including the follow-up.

### Connect the tool

Start SQLcl in this example directory. As the tool owner, apply the shared approval schema if needed, install the sampler, then connect it to the **package the stored Agent actually calls**. Back up the current package body first. Substitute its real name for `DB_ASSISTANT_FLOW` if your installation uses another name. The installer recognizes the investigation controller’s planner, dispatcher, worker and evidence code. On an unfamiliar implementation it stops before DDL and identifies the integration point. Keep these changes in the deployment’s package source when rebuilding it.

```sql
@schema/04_dictionary_requests.sql
@run/install_top_sql_task.sql
@run/connect_top_sql.sql DB_ASSISTANT_FLOW
GRANT EXECUTE ON DBA_DICT_REQUEST TO APP_USER;
GRANT EXECUTE ON DBA_TOP_SQL_TASK TO APP_USER;
```

A DBA grants the runtime account `SELECT ON SYS.V_$SQLSTATS`. The reviewer needs visibility of the view and its columns in `ALL_OBJECTS` and `ALL_TAB_COLUMNS`. Review `SQL_ID` (matching statements), `ELAPSED_TIME` (ranking) and `EXECUTIONS` (execution counts) using the existing column approval procedure. A fresh catalog requests all three. The demo starts with `SQL_ID` approved. Missing columns return together with individual request IDs and reasons. Approval applies to the catalog and the runtime account still needs the view privilege. [Review procedure](schema/04_dictionary_requests.sql) · [Oracle V$SQLSTATS](https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SQLSTATS.html)

### Run the question and the follow-up

Open one SQLcl session as the runtime user in the target PDB. Look up the registered name. Both calls below use `DB_ASSISTANT_V1`, the name used for verification. The registration example defaults to `DB_ASSISTANT_AGENT`. Use the name your query returns in both calls.

```sql
SELECT agent_name FROM SYS.USER_AI_AGENTS;
SET DEFINE OFF
SET LONG 1000000
SET LONGCHUNKSIZE 32767
VARIABLE question VARCHAR2(4000)
VARIABLE request_id VARCHAR2(32)
VARIABLE inputs CLOB
VARIABLE outputs CLOB
VARIABLE traces CLOB
```

**1. Measure the next minute.** Put the question in `request.question` and the request ID in `progress_context`. Each named input carries a serialized JSON string as its `value`. The sampler needs more than 65 seconds of remaining execution budget.

```sql
EXEC :question := 'Our screens are slow. Over the next minute, show the five SQL statements with the largest elapsed-time increase and how many times each ran.';
DECLARE
    request_text VARCHAR2(4000);
    progress_text VARCHAR2(4000);
BEGIN
    :request_id := LOWER(RAWTOHEX(SYS_GUID()));
    SELECT JSON_OBJECT('question' VALUE :question),
           JSON_OBJECT('request_id' VALUE :request_id, 'enabled' VALUE 'false' FORMAT JSON)
    INTO request_text, progress_text FROM dual;
    SELECT JSON_ARRAY(
        JSON_OBJECT('name' VALUE 'request', 'value' VALUE request_text),
        JSON_OBJECT('name' VALUE 'progress_context', 'value' VALUE progress_text)
        RETURNING CLOB)
    INTO :inputs FROM dual;
END;
/
EXEC :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name => 'DB_ASSISTANT_V1', inputs => :inputs, traces => :traces);
PRINT outputs
```

The function stores its return value in `:outputs`. `PRINT outputs` prints the envelope. The query below decodes its `result` field. For `PARTIAL`, have the DBA review the listed requests and commit the approvals in a separate session. Rerun all of step 1 to generate a fresh request ID. Continue in the same runtime session after you see `SUCCEEDED` and measured rows.

```sql
SELECT JSON_VALUE(:outputs, '$.result' RETURNING CLOB) AS result FROM dual;
```

**2. Ask the same Agent why the first row ranked highest.** Set the target ID to your application’s `conversation_context.target_id`. Extract the successful observation from the previous response’s `executed_queries` and send it with its UTC end time and the follow-up question. Look for `origin = HISTORY` in `sources` and `tool_calls = 0` in the answer.

```sql
VARIABLE target_id VARCHAR2(128)
EXEC :target_id := 'YOUR_CONVERSATION_TARGET_ID';
EXEC :question := 'In that measurement, did the first-ranked SQL run often or take longer per execution? Compare it with the other rows.';
DECLARE
    result_text CLOB;
    prior_result JSON_OBJECT_T;
    queries JSON_ARRAY_T;
    evidence JSON_OBJECT_T;
    measurement JSON_OBJECT_T;
    matches JSON_ARRAY_T := JSON_ARRAY_T();
    turn JSON_OBJECT_T := JSON_OBJECT_T();
    turns JSON_ARRAY_T := JSON_ARRAY_T();
    ctx JSON_OBJECT_T := JSON_OBJECT_T();
    request_doc JSON_OBJECT_T := JSON_OBJECT_T();
    request_text CLOB;
BEGIN
    SELECT JSON_VALUE(:outputs, '$.result' RETURNING CLOB ERROR ON ERROR ERROR ON EMPTY)
    INTO result_text FROM dual;
    prior_result := JSON_OBJECT_T.parse(result_text);
    queries := prior_result.get_array('executed_queries');
    IF prior_result.get_string('status') <> 'SUCCEEDED' OR queries IS NULL THEN
        RAISE_APPLICATION_ERROR(-20115, 'Run the approved measurement first');
    END IF;
    FOR i IN 0..queries.get_size()-1 LOOP
        evidence := TREAT(queries.get(i) AS JSON_OBJECT_T);
        IF evidence.get_string('tool') = 'top_sql_60s' AND evidence.get_string('status') = 'SUCCEEDED' THEN
            matches.append(evidence);
            measurement := evidence.get_object('data');
        END IF;
    END LOOP;
    IF matches.get_size() <> 1 OR measurement IS NULL OR NVL(measurement.get_number('row_count'), 0) < 1 THEN
        RAISE_APPLICATION_ERROR(-20115, 'The previous measurement has no ranked rows');
    END IF;
    turn.put('observed_at', measurement.get_string('ended_at'));
    turn.put('request_id', :request_id);
    turn.put('executed_queries', matches);
    turns.append(turn);
    ctx.put('target_id', :target_id);
    ctx.put('turns', turns);
    request_doc.put('conversation_context', ctx);
    request_doc.put('question', :question);
    request_text := request_doc.to_clob();
    SELECT JSON_ARRAY(JSON_OBJECT('name' VALUE 'request', 'value' VALUE request_text RETURNING CLOB)
                      RETURNING CLOB) INTO :inputs FROM dual;
END;
/
EXEC :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name => 'DB_ASSISTANT_V1', inputs => :inputs, traces => :traces);
PRINT outputs
```

The same operations are available as shortcuts. [Measurement script](run/execute_top_sql.sql) · [Follow-up script](run/explain_top_sql.sql)

The tool samples the current instance twice, 60 seconds apart, under the caller’s privileges. It matches SQL IDs seen in both samples, excludes decreasing counters and zero elapsed-time increases, and sorts by elapsed-time increase with SQL ID as a stable tie-breaker. It returns UTC sample times and up to five rows. Execution counts can be zero for in-flight work. The ratio of elapsed-time increase to execution-count increase is an interval estimate and is defined only for a positive count. Parallel execution can accumulate time across workers. [Sampler](run/install_top_sql_task.sql) · [Oracle column definitions](https://docs.oracle.com/en/database/oracle/oracle-database/26/refrn/V-SQLSTATS.html)

### What the verified run returned

On 2026-12-13, an isolated approval catalog on Oracle AI Database 23.26.4.1.0 started with `SQL_ID` approved. The same registered Agent returned `PARTIAL` with requests **#21** for `ELAPSED_TIME` and **#22** for `EXECUTIONS`. Approving #21 left only #22 on the next call. Once both were approved, the Agent returned five rows for **05:32:04.898–05:33:05.766 UTC**. Independent SQL over the same two samples reproduced every rank and both counters.

| SQL alias | Elapsed time added (s) | Executions added |
| --- | ---: | ---: |
| SQL A | 25.762071 | 1,640 |
| SQL B | 4.628897 | 145,439 |
| SQL C | 3.716050 | 205 |
| SQL D | 3.692368 | 204 |
| SQL E | 3.677945 | 206 |

The follow-up cited that original observation with zero new tool calls. SQL B ran about 89 times as often as A. A accumulated more elapsed time because its interval estimate was about 15.71 ms per execution, compared with 0.032 ms for B. These figures guide the next investigation. Linking a statement to the slow screen requires application evidence.

A separate run of the Korean direct-call example on 13 December 2026 returned five rows from 08:39:25.994 to 08:40:26.733 UTC with the columns already approved. The measurement returned `SUCCEEDED` with one tool call. The follow-up returned `SUCCEEDED`, `HISTORY` and zero tool calls. A separate check of the original lock-wait question succeeded with zero waiting sessions.

## Refresh the knowledge SQL

Maintainers need Python 3.9 or later with its standard library. Run the following commands from this example directory. The first downloads the `db/` documents from a pinned `oracle/skills` commit and writes a local snapshot. The second reads that file to regenerate the SQL.

```sh
python3 knowledge/manage_chunks.py snapshot \
  --commit 014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1 \
  --out /tmp/db-assistant-agent/snapshot.json

python3 knowledge/manage_chunks.py sql \
  --snapshot /tmp/db-assistant-agent/snapshot.json \
  --out knowledge
```

Change the commit SHA in the first command to use a different revision. The snapshot contains source text and hashes, chunks and line numbers, the fetch time, and the upstream license. Each chunk ID is derived from the commit, path, and line range. The same snapshot file generates identical SQL. Fetching the same commit again records a new fetch time. After refreshing the SQL, update both README editions with the commit, document and chunk counts, and table name.

## Sources and license

The DB Assistant table definitions, Agent Spec, and chunk management tool are distributed under UPL 1.0. [UPL 1.0 license](https://oss.oracle.com/licenses/upl/)

Copyright (c) 2026 Oracle and/or its affiliates.

The document collection comes from the `db/` directory of `oracle/skills` at commit `014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1`. The snapshot SQL includes the upstream 2025 copyright notice and the full UPL 1.0 text. [Source documents](https://github.com/oracle/skills/tree/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/db) · [Upstream license](https://github.com/oracle/skills/blob/014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1/LICENSE.txt)
