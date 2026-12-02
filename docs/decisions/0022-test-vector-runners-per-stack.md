# 0022. Shared test vectors: each stack runs a suite once it uses the rule

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: PLAN §17.2; how the Definition of Done rule "both stacks pass every shared test vector" is applied

## Context
CLAUDE.md's Definition of Done says "both stacks pass every shared test vector". In v1, some rules run
only on the device (SPEC §4):
- report counting (`reports/counting`)
- recurrence expansion (`recurrence/expand`)
- budget progress (`budgets/progress`)

The server needs them only in v1.1: the AI assistant's tools and the backstop occurrence generator.
Writing C# implementations in v1 only so that the vectors pass would mean code with no caller, and a
second copy of each rule to maintain.

## Decision
- Each suite in `contracts/test-vectors/` is marked, per stack, with the phase in which that stack's
  runner arrives. The catalog is in PLAN §17.2.
- A stack gets a runner in the phase in which it **first uses** the rule. For the three suites above,
  the C# runners arrive in v1.1, together with their first server-side caller.
- "Both stacks pass every vector" applies to the stacks marked for the current phase. A catalog test
  fails if a suite has no runner in a stack it's marked for.
- Suites the server already uses in v1 (money, time, IDs, normalization, merge, validation) have
  runners in both stacks from the phase in which they're introduced.

## Consequences
- v1 has no unused C# domain code for reports, recurrence or budgets.
- When the v1.1 server needs one of those rules, its C# runner is part of that sub-phase's Definition of
  Done. The existing vectors then prove the two implementations agree.
