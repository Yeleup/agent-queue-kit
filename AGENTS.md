<!-- agent-queue:begin (the Orca plugin Agent Queue writes this block) -->
<!-- agent-queue plugin rule v2 -->
# Agent Task Queue

Code changes of this project go through its queue of agent tasks, led by the Orca plugin «Agent Queue». When the user asks for a code change (feature, bug fix, refactoring, migration, UI change), call `queue.rule` — a tool of the plugin's MCP server `agent-queue` — with `project`, the absolute path of this checkout, and follow the rule it returns.

Without the tools of `agent-queue` in this session, put nothing into the queue in another way: tell the user that the queue works in a session started by Orca with the plugin «Agent Queue» on. «Сделай сам» or «без очереди»: the change is made in this session, without the queue.

The agent of a queue task follows its task, not this rule.
<!-- agent-queue:end -->
