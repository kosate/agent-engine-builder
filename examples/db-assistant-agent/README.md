# DB Assistant Agent

English | [한국어](README.ko.md)

DB Assistant is a Flow that answers questions using observations from the Oracle data dictionary and passages from documentation. When investigating a lock wait, for example, it can report which sessions are waiting and cite the passage that explains the wait. This example includes the table definitions, SQL to load the document collection, and the Agent Spec that connects the tools and model.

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

To register and run the Flow, provision the nine tool procedures in the `DBA_FLOW` package on the target database. They depend on `DBA_GUARD` to restrict dictionary queries and on packages for document search, passage retrieval, progress tracking, and inspection. Replace `YOUR_TOOL_SCHEMA`, `YOUR_OCI_MODEL`, `YOUR_OCI_CREDENTIAL`, and the `example.invalid` URL in the spec with your environment's settings.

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
