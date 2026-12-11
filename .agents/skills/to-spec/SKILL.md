---
name: to-spec
description: "Turn the current conversation into a spec and publish it to the project issue tracker: no interview, just synthesis of what you've already discussed."
disable-model-invocation: true
---

This skill takes the current conversation context and codebase understanding and produces a spec. Do NOT interview the user; just synthesize what you already know.

The issue tracker and the triage labels of this workspace are in `docs/agents/issue-tracker.md` and `docs/agents/triage-labels.md`. Read them before you publish.

## Arguments

None: `/to-spec` takes no argument. The subject of the spec comes from the conversation. Text after the skill name is a part of the conversation.

## Process

1. Explore the codebase to understand its current state, if you haven't already. For a service, start in its project folder `projects/<name>/` (`CODEBASE.md`, then the source repository it names). Use the domain glossary vocabulary throughout the spec, and respect any ADRs in the area you're touching (`docs/agents/domain.md` says which ones to read).

2. Sketch out the seams at which you're going to test the feature. Existing seams should be preferred to new ones. Use the highest seam possible. If new seams are needed, propose them at the highest point you can. The fewer seams across the codebase, the better - the ideal number is one.

Check with the user that these seams match their expectations.

3. Write the spec using the template below, then publish it to the issue tracker as `spec.md` in a new `.scratch/<feature-slug>/` folder: under `projects/<name>/` for a service, at the root for the harness. Set its `Status:` line to `ready-for-agent` - no need for additional triage.

<spec-template>

## Problem Statement

The problem that the user is facing, from the user's perspective.

## Solution

The solution to the problem, from the user's perspective.

## User Stories

A LONG, numbered list of user stories. Each user story should be in the format of:

1. As an <actor>, I want a <feature>, so that <benefit>

<user-story-example>
1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
</user-story-example>

This list of user stories should be extremely extensive and cover all aspects of the feature.

## Implementation Decisions

A list of implementation decisions that were made. This can include:

- The modules that will be built/modified
- The interfaces of those modules that will be modified
- Technical clarifications from the developer
- Architectural decisions
- Schema changes
- API contracts
- Specific interactions

Do NOT include specific file paths or code snippets. They may end up being outdated very quickly.

Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it within the relevant decision and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.

## Testing Decisions

A list of testing decisions that were made. Include:

- A description of what makes a good test (only test external behavior, not implementation details)
- Which modules will be tested
- Prior art for the tests (i.e. similar types of tests in the codebase)

## Out of Scope

A description of the things that are out of scope for this spec.

## Further Notes

Any further notes about the feature.

</spec-template>

## Result

End the last message of the skill with the result block. Give it in each case: at a terminal too, and also when you stop before the end of the skill. When you ask the user a question and wait for the answer, the skill has not ended: give the result block at the end of the skill.

```text
result: to-spec
outcome: <done or stopped>
reason: <one line; empty when the outcome is done>
spec: <the path of the spec file that you wrote; empty when you wrote none>
```

- The result block is the last lines of the message: one `name: value` line for each field, in the order of the template, with no other line between them. The last line of the message is the line of the last field, so put no code fence around the block. Each field is present, also with an empty value: then the line is the name and the colon.
- `result` is the name of the skill. `outcome` is `done` or `stopped`: `done` when you published the spec, `stopped` when you did not reach the end of the skill. `reason` is one line that says why you stopped. It is empty when the outcome is `done`.
- `spec` is the path of the `spec.md` that you wrote. A path starts at the root of the harness and has no whitespace, for example `projects/orders/.scratch/refunds/spec.md`.
