---
name: to-tickets
description: Break a plan, spec, or the current conversation into a set of tracer-bullet tickets, each declaring its blocking edges, published as one markdown file per ticket in the local issue tracker.
argument-hint: "<spec file>"
disable-model-invocation: true
---

# To Tickets

Break a plan, spec, or conversation into a set of **tickets**: tracer-bullet vertical slices, each declaring the tickets that **block** it.

The issue tracker and the triage labels of this workspace are in `docs/agents/issue-tracker.md` and `docs/agents/triage-labels.md`. Read them before you publish.

## Arguments

`/to-tickets <spec file>`. The spec file is the path of a `spec.md`, from the root of the harness. With no argument, break the spec, the plan or the discussion of the conversation.

## Process

### 1. Gather context

Work from whatever is already in the conversation context. Read the spec file of the argument in full, its `## Comments` included.

### 2. Explore the codebase (optional)

If you have not already explored the codebase, do so to understand the current state of the code. Ticket titles and descriptions should use the project's domain glossary vocabulary, and respect ADRs in the area you're touching (`docs/agents/domain.md`).

Look for opportunities to prefactor the code to make the implementation easier. "Make the change easy, then make the easy change."

### 3. Draft vertical slices

Break the work into **tracer bullet** tickets.

<vertical-slice-rules>

- Each slice cuts a narrow but COMPLETE path through every layer (schema, API, UI, tests): vertical, NOT a horizontal slice of one layer
- A completed slice is demoable or verifiable on its own
- Each slice is sized to fit in a single fresh context window
- Any prefactoring should be done first

</vertical-slice-rules>

Give each ticket its **blocking edges**: the other tickets that must complete before it can start. A ticket with no blockers can start immediately.

**Wide refactors are the exception to vertical slicing.** A **wide refactor** is one mechanical change (rename a column, retype a shared symbol) whose **blast radius** fans across the whole codebase, so a single edit breaks thousands of call sites at once and no vertical slice can land green. Don't force it into a tracer bullet; sequence it as **expand–contract**. First expand: add the new form beside the old so nothing breaks. Then migrate the call sites over in batches sized by blast radius (per package, per directory), each batch its own ticket blocked by the expand, keeping CI green batch to batch because the old form still exists. Finally contract: delete the old form once no caller remains, in a ticket blocked by every migrate batch. When even the batches can't stay green alone, keep the sequence but let them share an integration branch that all block a final integrate-and-verify ticket; green is promised only there.

### 4. Quiz the user

Present the proposed breakdown as a numbered list. For each ticket, show:

- **Title**: short descriptive name
- **Blocked by**: which other tickets (if any) must complete first
- **What it delivers**: the end-to-end behaviour this ticket makes work

Ask the user:

- Does the granularity feel right? (too coarse / too fine)
- Are the blocking edges correct: does each ticket only depend on tickets that genuinely gate it?
- Should any tickets be merged or split further?

Iterate until the user approves the breakdown.

### 5. Publish the tickets to the issue tracker

Publish the approved tickets as local files, in the spec's `.scratch/<feature-slug>/` folder (`docs/agents/issue-tracker.md` says which folder: `projects/<name>/.scratch/` for a service, the root `.scratch/` for the harness). Write one file per ticket under `.scratch/<feature-slug>/issues/<NN>-<slug>.md`, numbered from `01` in dependency order (blockers first). Each file's `Blocked by:` line lists the numbers it depends on. Use the per-ticket file template below: one ticket per file, never a single combined file. Set each ticket's `Status:` to `ready-for-agent` unless instructed otherwise; the tickets are agent-grabbable by construction.

Work the **frontier**: any ticket whose blockers are all done. For a purely linear chain that means top to bottom.

Do NOT change the spec's `Status:` line.

<local-ticket-template>

# <NN> — <Ticket title>

Status: ready-for-agent
Blocked by: <the numbers of the tickets that gate this one, or None>

**What to build:** the end-to-end behaviour this ticket makes work, from the user's perspective, not a layer-by-layer implementation list.

- [ ] Acceptance criterion 1
- [ ] Acceptance criterion 2

</local-ticket-template>

Avoid specific file paths or code snippets: they go stale fast. Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.

## Result

End the last message of the skill with the result block. Give it in each case: at a terminal too, and also when you stop before the end of the skill. When you ask the user a question and wait for the answer, the skill has not ended: give the result block at the end of the skill.

```text
result: to-tickets
outcome: <done or stopped>
reason: <one line; empty when the outcome is done>
spec: <the path of the spec file>
tickets: <the path of each ticket file that you wrote, in the order of the numbers>
```

- The result block is the last lines of the message: one `name: value` line for each field, in the order of the template, with no other line between them. The last line of the message is the line of the last field, so put no code fence around the block. Each field is present, also with an empty value: then the line is the name and the colon.
- `result` is the name of the skill. `outcome` is `done` or `stopped`: `done` when you published the approved tickets, `stopped` when you did not reach the end of the skill. `reason` is one line that says why you stopped. It is empty when the outcome is `done`.
- `spec` is the path of the spec file of the argument or of the conversation. It is empty when you broke a plan or a discussion with no spec file.
- `tickets` lists the path of each ticket file that you wrote, in the order of the numbers. It is empty when you wrote none.
- A path starts at the root of the harness and has no whitespace, for example `projects/orders/.scratch/refunds/issues/01-schema.md`. A list separates its items with one space.
