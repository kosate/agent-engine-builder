# Conversations and recovery

Identify which boundary the application has to cross. A single request with a final answer can use ordinary immediate or stored execution. Asking a user a question and waiting for a later reply needs a conversation ID and a caller that can continue it. Recovering after interruption needs durable execution and a replay policy. [Oracle conversations and recovery](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/conversations-and-recovery.html)

## Confirm release support

Check the target database release, its public documentation, and the visible package overloads before generating executable continuation or recovery SQL. Verify `InputMessageNode`, `OutputMessageNode`, and their placement when relevant. For `EXECUTE_AGENT`, `RESUME_AGENT`, and `GET_CONVERSATION_HISTORY`, confirm parameter types, directions, return values, and the meaning of each overload. The ordinary immediate execution example establishes only the single-call API. If a required interface is unconfirmed, return the lifecycle design and identify the missing release or signature. [Database preflight](database.md) · [Execute an Agent](https://docs.oracle.com/en/database/oracle/oracle-database/26/odbae/execute-an-agent.html)

In the caller design, label two operations explicitly. **Continue after a reply** uses the documented interface that takes the waiting conversation's ID and its next user message. **Recover after interruption** uses the documented operation for the existing durable execution and its last confirmed state. Record the callable signature and allowed status beside each operation, even when a release exposes both through overloads of the same routine.

## Caller lifecycle when supported

| Transition | Caller action and evidence |
|---|---|
| First invocation | Start once and associate the returned conversation ID with the authenticated application user. Save the status and messages from this call. |
| `WAITING_FOR_INPUT` | Show the newly returned messages in order. Accept the next reply under the same user and conversation ID, then invoke the verified continuation interface once. |
| `COMPLETED` | Return the final typed output. For full ordered history, use the documented history interface. `new_messages` contains messages from the current invocation. |
| `FAILED` or lost connection | Record the status or last confirmed event. Check the durable execution state before choosing a recovery operation. Keep the user's next message separate from failure replay. |

For example, the application starts a ticket lookup, receives a question for the ticket ID, and renders it once. The same user submits `T42` with the retained ID. The caller records the second status, displays the messages from that invocation, and checks the history for both turns. Keep long messages intact in CLOBs. Put input waits before parallel work when possible and verify any nested wait against the target release.

## Side effects across recovery

A tool can finish a write before the engine records its result. For operations such as creating a ticket, pass an application-owned idempotency key and make the tool recognize an already completed operation. A static node ID can identify several visits inside a loop. Correlate the replay to the request and logical operation. Test interruption after the tool takes effect, resume, and check that exactly one business record exists. Record that test independently of normal two-turn continuation. [Verification](verification.md)
