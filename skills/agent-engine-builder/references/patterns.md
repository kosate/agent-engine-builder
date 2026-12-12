# Choosing a Flow pattern

Start with the caller's acceptance criterion. A list of known keys plus a known query usually needs a deterministic lookup. Add a model when it contributes an actual decision, such as selecting relevant evidence or choosing between allowed tools.

| Business need | Shape | What to verify |
|---|---|---|
| Apply known steps in order | `StartNode → ToolNode → EndNode`. Use `FlowNode` for a reusable child Flow. | Supply the first tool's inputs and connect its outputs through to the terminal contract. |
| Choose one path | A deterministic check emits a decision value. `BranchingNode` maps it to the next step. | Exercise every reachable branch, including a missing or unexpected value according to the business contract. |
| Apply one lookup per item | `MapNode` with a typed child Flow. Use `ParallelMapNode` for independent items. | Match each `iterated_` input's item type to the child input and each `collected_` output to the reduction. Test empty, duplicate and failed items. |
| Combine independent analyses | `ParallelFlowNode` invokes distinct child Flows. | Give each output an unambiguous producer. Pass required context explicitly to each branch. |
| Select evidence for a decision | Retrieve evidence, let an `LlmNode` select candidate IDs, then have code validate IDs and restore source values. | Empty evidence has an explicit outcome. Check relevance as well as ID membership. |
| Investigate until evidence is sufficient | A cyclic Flow updates explicit state and branches to a terminal node on completion or exhaustion. | Initialize state once and check budgets before further work. Exercise early completion, failed tools, retries and exhaustion. |

[Oracle MapNode](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/mapnode.html) · [Parallelism](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/parallelism.html) · [Control flow and data flow](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/control-flow-and-data-flow.html)

## Keep duplicate inputs distinguishable

For the input `["A100","A200","A100"]`, attach the original position to each item before dispatch and return position, ID and status from the child Flow. If the caller needs input order, assemble positions 1, 2, 3 after collection. Match errors to their positions too. Decide whether a missing item returns an item-level error or fails the batch. Verify the result using repeated IDs and branches that finish in a different order. Independent sessions need their context as input.

See the [complete parallel batch example](#complete-example-for-a-parallel-batch) for the parent and child port declarations.

## Give repeated work a stopping rule

For example, let a caller authorize three investigation rounds and two external lookups. The application or a PL/SQL tool initializes counters and a deadline for each request, checks them before dispatch, and records consumed attempts. Route invalid or duplicate model decisions to a bounded path. Decide how failed calls consume the budget and set a per-call timeout for in-flight work. A back edge carries updated state to the next visit. Initialization must also supply values on the first visit.

Return distinct business outcomes for “sufficient evidence,” “insufficient evidence,” and “budget exhausted.” Test a request that tries a third lookup, plus a subsequent request with fresh counters. Choose limits for the actual workload.

## Optional progress reporting

When the caller needs updates during long-running work, an application can publish progress to an existing Oracle Transactional Event Queue (TEQ). Pass a request ID and an item or branch ID into each worker. Give repeated visits separate identifiers. A consumer can associate duplicate list items and nested work using those values. Keep event payloads small and omit sensitive inputs.

An event shows that a stage was observed. Use the engine return or trace to establish execution completion and the expected output to establish business success. If a branch fails before publishing its final event, record its completion as unknown. Queue creation, access, and retention belong to the application's deployment design.

## Complete example for a parallel batch

The parent accepts an array of orders. Each object carries its caller-assigned position through an independent child Flow. For positions 1, 2, 3 and IDs A100, A200, A100, both occurrences of A100 must survive collection. This example only copies synthetic data and requires no model, tool, or table.

Supply this named input to `DBMS_AI_AGENT.EXECUTE_IMMEDIATE` using the same CLOB interface as the [single-item example](database.md).

```json
[{"name":"orders","value":[{"position":1,"order_id":"A100"},{"position":2,"order_id":"A200"},{"position":3,"order_id":"A100"}]}]
```

The `ParallelMapNode` feeds each `iterated_item` element into the child’s `item` port. The child returns that object as `row`. The reducer keyed by `row` appends it to `collected_row`, which the parent publishes as `rows`. The expected result contains exactly three rows. Check each position and its typed values once, then sort by position if the caller requires input order.

```json
{
  "agentspec_version": "26.1.0",
  "component_type": "Flow",
  "id": "positioned-orders",
  "name": "positioned orders",
  "inputs": [
    {
      "title": "orders",
      "type": "array",
      "items": {
        "title": "item",
        "type": "object",
        "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
        "required": ["position", "order_id"]
      }
    }
  ],
  "outputs": [
    {
      "title": "rows",
      "type": "array",
      "items": {
        "title": "row",
        "type": "object",
        "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
        "required": ["position", "order_id"]
      }
    }
  ],
  "start_node": {"$component_ref": "batch-entry"},
  "nodes": [{"$component_ref": "batch-entry"}, {"$component_ref": "map-orders"}, {"$component_ref": "batch-exit"}],
  "control_flow_connections": [
    {
      "component_type": "ControlFlowEdge",
      "id": "positioned-orders-step-1",
      "name": "positioned orders step 1",
      "from_node": {"$component_ref": "batch-entry"},
      "from_branch": "next",
      "to_node": {"$component_ref": "map-orders"}
    },
    {
      "component_type": "ControlFlowEdge",
      "id": "positioned-orders-step-2",
      "name": "positioned orders step 2",
      "from_node": {"$component_ref": "map-orders"},
      "from_branch": "next",
      "to_node": {"$component_ref": "batch-exit"}
    }
  ],
  "data_flow_connections": [
    {
      "component_type": "DataFlowEdge",
      "id": "dispatch-orders",
      "name": "dispatch orders",
      "source_node": {"$component_ref": "batch-entry"},
      "source_output": "orders",
      "destination_node": {"$component_ref": "map-orders"},
      "destination_input": "iterated_item"
    },
    {
      "component_type": "DataFlowEdge",
      "id": "return-rows",
      "name": "return rows",
      "source_node": {"$component_ref": "map-orders"},
      "source_output": "collected_row",
      "destination_node": {"$component_ref": "batch-exit"},
      "destination_input": "rows"
    }
  ],
  "$referenced_components": {
    "batch-entry": {
      "component_type": "StartNode",
      "id": "batch-entry",
      "name": "batch entry",
      "inputs": [
        {
          "title": "orders",
          "type": "array",
          "items": {
            "title": "item",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "outputs": [
        {
          "title": "orders",
          "type": "array",
          "items": {
            "title": "item",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "branches": ["next"]
    },
    "map-orders": {
      "component_type": "ParallelMapNode",
      "id": "map-orders",
      "name": "map orders",
      "inputs": [
        {
          "title": "iterated_item",
          "type": "array",
          "items": {
            "title": "item",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "outputs": [
        {
          "title": "collected_row",
          "type": "array",
          "items": {
            "title": "row",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "branches": ["next"],
      "subflow": {"$component_ref": "pass-order"},
      "reducers": {"row": "append"}
    },
    "batch-exit": {
      "component_type": "EndNode",
      "id": "batch-exit",
      "name": "batch exit",
      "inputs": [
        {
          "title": "rows",
          "type": "array",
          "items": {
            "title": "row",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "outputs": [
        {
          "title": "rows",
          "type": "array",
          "items": {
            "title": "row",
            "type": "object",
            "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
            "required": ["position", "order_id"]
          }
        }
      ],
      "branches": [],
      "branch_name": "next"
    },
    "pass-order": {
      "component_type": "Flow",
      "id": "pass-order",
      "name": "pass order",
      "inputs": [
        {
          "title": "item",
          "type": "object",
          "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
          "required": ["position", "order_id"]
        }
      ],
      "outputs": [
        {
          "title": "row",
          "type": "object",
          "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
          "required": ["position", "order_id"]
        }
      ],
      "start_node": {"$component_ref": "item-entry"},
      "nodes": [{"$component_ref": "item-entry"}, {"$component_ref": "item-exit"}],
      "control_flow_connections": [
        {
          "component_type": "ControlFlowEdge",
          "id": "pass-order-step-1",
          "name": "pass order step 1",
          "from_node": {"$component_ref": "item-entry"},
          "from_branch": "next",
          "to_node": {"$component_ref": "item-exit"}
        }
      ],
      "data_flow_connections": [
        {
          "component_type": "DataFlowEdge",
          "id": "copy-item",
          "name": "copy item",
          "source_node": {"$component_ref": "item-entry"},
          "source_output": "item",
          "destination_node": {"$component_ref": "item-exit"},
          "destination_input": "row"
        }
      ],
      "$referenced_components": {
        "item-entry": {
          "component_type": "StartNode",
          "id": "item-entry",
          "name": "item entry",
          "inputs": [
            {
              "title": "item",
              "type": "object",
              "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
              "required": ["position", "order_id"]
            }
          ],
          "outputs": [
            {
              "title": "item",
              "type": "object",
              "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
              "required": ["position", "order_id"]
            }
          ],
          "branches": ["next"]
        },
        "item-exit": {
          "component_type": "EndNode",
          "id": "item-exit",
          "name": "item exit",
          "inputs": [
            {
              "title": "row",
              "type": "object",
              "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
              "required": ["position", "order_id"]
            }
          ],
          "outputs": [
            {
              "title": "row",
              "type": "object",
              "properties": {"position": {"type": "integer"}, "order_id": {"type": "string"}},
              "required": ["position", "order_id"]
            }
          ],
          "branches": [],
          "branch_name": "next"
        }
      }
    }
  }
}
```
