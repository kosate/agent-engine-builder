# Agent Engine Builder

English | [한국어](README.ko.md)

Agent Engine Builder is a community Codex skill for designing and reviewing Agents and Flows for Oracle AI Database Agent Engine. Use it to generate an Agent Spec and write SQL to run it with `DBMS_AI_AGENT`. The included specs target Agent Spec 26.1.0.

**Investigate slow screens from SQLcl** · [Watch the full 35-second DB Assistant demo (MP4)](examples/db-assistant-agent/demo/top-sql.en.mp4)

<a href="examples/db-assistant-agent/demo/top-sql.en.mp4">
  <picture>
    <source media="(max-width: 480px)" srcset="examples/db-assistant-agent/demo/top-sql.en.compact.gif">
    <img src="examples/db-assistant-agent/demo/top-sql.en.gif" alt="SQLcl shows the question, the EXECUTE_AGENT call to DB_ASSISTANT_V1, DBA approvals, the five ranked SQL statements and a follow-up using the same measurement.">
  </picture>
</a>

## Install the skill

Clone this repository and run these commands from its root for a first-time installation in your Codex user skills directory.

```sh
mkdir -p ~/.codex/skills
test ! -e ~/.codex/skills/agent-engine-builder && cp -R skills/agent-engine-builder ~/.codex/skills/
```

Start a new Codex session and invoke `$agent-engine-builder`. The skill replies in the language you use. The installed folder contains the skill instructions, reference guides, and license. [Skill instructions](skills/agent-engine-builder/SKILL.md)

## Examples

- **DB Assistant** is a Flow that answers questions using the Oracle data dictionary and documentation. The example includes table definitions, SQL to load 192 source documents, the Agent Spec, and a tool to refresh the document chunks. [DB Assistant example](examples/db-assistant-agent/README.md)
- The skill guides include a ticket lookup Agent, a Flow that returns its input string, and a parallel Flow that preserves the input positions of duplicate order IDs. [Agent and Flow examples](skills/agent-engine-builder/references/authoring.md) · [Parallel Flow example](skills/agent-engine-builder/references/patterns.md#complete-example-for-a-parallel-batch)

## Source and license

The guidance on designing, reviewing, generating, and running specs builds on Oracle's `oracle-agent-engine-builder` skill. This project adds Agent and Flow examples, SQL and OCI configuration examples, and procedures for verifying results. [Oracle skill and references](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine)

The skill, guides, and examples in this repository are distributed under the Universal Permissive License (UPL) 1.0. External documents are subject to their publishers' terms. [Project license](LICENSE.txt) · [License included with the skill](skills/agent-engine-builder/LICENSE.md)
