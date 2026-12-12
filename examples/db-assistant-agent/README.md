# DB Assistant Agent

English | [한국어](README.ko.md)

DB Assistant is a Flow that answers questions using observations from the Oracle data dictionary and passages from documentation. When investigating a lock wait, for example, it can report which sessions are waiting and cite the passage that explains the wait. This example includes the table definitions, SQL to load the document collection, and the Agent Spec that connects the tools and model.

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
| `RUN_TASK` | Execute one task and return its result. | `single`, `db-assistant-worker-1--execute`, `db-assistant-worker-2--execute` | `task` | `result` |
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
| [schema/](schema/) | Seven installation, snapshot, and dictionary tables, two progress tables, and two inspection tables |
| [knowledge/](knowledge/) | Document chunk table, load scripts, and a maintenance tool that regenerates SQL from a pinned commit |
| [spec/agent-spec.json](spec/agent-spec.json) | Agent Spec 26.1.0 Flow with display name `db-assistant-agent` and graph ID `db-assistant-v1` |

## Create the tables and load the documents with SQLcl

Start SQLcl in this example directory and connect to an empty example schema in Oracle AI Database 26ai. The account needs permission to create tables and a tablespace quota. All load scripts are included, so this step requires only SQLcl and the database connection.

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

To enable document search in DB Assistant, configure and verify a Hybrid Vector Index, set the snapshot to `READY`, and point `DBA_SETTINGS.active_snapshot` to it. On the target database, populate the dictionary tables with the object IDs, views, and columns that the Flow may query, and grant the corresponding read privileges.

## Read the Agent Spec

The top-level Flow has 25 nodes. Its `request` input is a string containing a JSON question object, such as `{"question":"How can I check for lock waits?"}`. The `progress_context` input is a string that defaults to `"{}"`. The Flow plans the investigation, gathers evidence from tools invoked individually or in parallel, and returns its answer in the `result` string.

The schema scripts create tables. Before registering the Flow, provision the `DB_ASSISTANT_FLOW` package in the target tool schema with the nine procedure signatures listed above, and grant the execution account access to the package. For an existing deployment using `DBA_FLOW`, make the procedures available under the new package name and check its grants and package dependencies before switching specs. These include `DBA_GUARD` for dictionary access, as well as the document search, passage retrieval, progress, and inspection packages. Replace `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`, and the `example.invalid` URL with your environment's settings.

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
