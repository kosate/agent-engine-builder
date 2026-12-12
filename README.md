# Agent Engine Builder

English | [한국어](README.ko.md)

Agent Engine Builder is a community Codex skill for designing and reviewing Agents and Flows for Oracle AI Database Agent Engine. Use it to generate an Agent Spec and write SQL to run it with `DBMS_AI_AGENT`. The included specs target Agent Spec 26.1.0.

## Install the skill

Clone this repository and run these commands from its root for a first-time installation in your Codex user skills directory.

```sh
mkdir -p ~/.codex/skills
test ! -e ~/.codex/skills/agent-engine-builder && cp -R skills/agent-engine-builder ~/.codex/skills/
```

Start a new Codex session and invoke `$agent-engine-builder`. The installed folder contains the skill instructions, reference guides, and license. [Skill instructions](skills/agent-engine-builder/SKILL.md)

## Examples

- **DB Assistant** is a Flow that answers questions using the Oracle data dictionary and documentation. The example includes table definitions, SQL to load 192 source documents, the Agent Spec, and a tool to refresh the document chunks. [DB Assistant example](examples/db-assistant-agent/README.md)
- The skill guides include a ticket lookup Agent, a Flow that returns its input string, and a parallel Flow that preserves the input positions of duplicate order IDs. [Agent and Flow examples](skills/agent-engine-builder/references/authoring.md) · [Parallel Flow example](skills/agent-engine-builder/references/patterns.md#complete-example-for-a-parallel-batch)

## Maintaining the guides

Keep the English `README.md` and Korean `README.ko.md` together at the repository root and in each example directory. Add or update both in the same commit when introducing an example or changing commands, prerequisites, or data sources. Link to example guides in the reader's language. Both editions use the same SQL, Agent Specs, and Python tools. The Codex skill instructions and references are in English, and the skill is instructed to reply in the user's language.

For each example, derive a Mermaid overview and a collapsible full graph from its Agent Spec. For a Flow, follow the declared control edges, branch labels, and nested Flows. For an Agent that selects tools at runtime, connect the model to the tools it can choose. List each tool's role, calling nodes or agent, and input and output ports. If the spec declares no tools, say so. Update the graphs and tool tables in both languages when the spec changes.

## Source and license

The guidance on designing, reviewing, generating, and running specs builds on Oracle's `oracle-agent-engine-builder` skill. This project adds Agent and Flow examples, SQL and OCI configuration examples, and procedures for verifying results. [Oracle skill and references](https://github.com/oracle/skills/tree/ee12fa7d60f6cfd4ec67dc60656a85bde451096a/db/agent-engine)

The skill, guides, and examples in this repository are distributed under the Universal Permissive License (UPL) 1.0. External documents are subject to their publishers' terms. [Project license](LICENSE.txt) · [License included with the skill](skills/agent-engine-builder/LICENSE.md)
