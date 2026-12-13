# Repository Guidelines

## Project structure

The installable Codex skill lives in `skills/agent-engine-builder/`. Edit `SKILL.md` for skill behavior and `references/` for Oracle authoring, execution, and verification guidance. Keep the bundled UPL license with the skill.

Each example lives in `examples/<agent-name>/`. In `db-assistant-agent/`, `spec/agent-spec.json` defines the Flow, `schema/` contains table DDL, and `knowledge/` contains the snapshot generator, SQL loader, and generated topic files.

## Development commands

The skill runs directly from its Markdown files. Follow the [installation guide](README.md#install-the-skill), then invoke `$agent-engine-builder` in a new Codex session.

To refresh DB Assistant knowledge, run these commands from `examples/db-assistant-agent/` with Python 3.9 or later. The first fetches the pinned Oracle source. The second regenerates SQL offline.

```sh
python3 knowledge/manage_chunks.py snapshot --commit 014cdb29f12dfa6a689bbe8a80ee1c5f0bf15be1 --out /tmp/db-assistant-agent/snapshot.json
python3 knowledge/manage_chunks.py sql --snapshot /tmp/db-assistant-agent/snapshot.json --out knowledge
```

Keep intermediate snapshots outside the repository. Preserve source URLs and copyright notices when regenerating data.

## Style and documentation

Use kebab-case for example directories, two-space indentation for Agent Spec JSON, and four spaces and `snake_case` for Python. Number schema scripts in execution order, as in `01_core_tables.sql`.

Keep `README.md` (English) and `README.ko.md` (Korean) together at the root and in each example directory. Update both in the same commit when adding or changing examples, commands, prerequisites, or data sources. Link to examples in the reader’s language. Both editions share SQL, Agent Specs, and Python tools. Write skill instructions and references in English.

When adding or changing an Agent Spec, update the Mermaid overview, collapsible full graph, and tool table in both editions. For Flows, follow the declared control edges, branch labels, and nested Flows. For Agents, connect the model to each tool it can select at runtime. List each tool’s role, calling nodes or Agent, and input and output ports. State when a spec declares no tools. Preserve branch labels, procedure names, and port names across translations.

## Verification

Validation is task-specific. From the repository root, run `git diff --check` for whitespace and `jq empty examples/db-assistant-agent/spec/agent-spec.json` for JSON syntax. For Flow changes, resolve component references within each Flow, compare graph edges and tool bindings, and render both README editions. Report offline checks and live database results separately. Use the [SQLcl instructions](examples/db-assistant-agent/README.md#create-the-tables-and-load-the-documents-with-sqlcl) for a database load into an empty example schema.

## Commits and pull requests

Use short imperative commit subjects, following the history’s “Add”, “Document”, and “Provide” pattern. In a pull request, identify the affected skill or example, explain what changes for users, list the checks performed, and link a related issue when applicable.
