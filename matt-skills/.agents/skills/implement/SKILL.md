---
name: implement
description: "Implement a piece of work based on a spec or set of tickets."
disable-model-invocation: true
---

Implement one ticket only — the ticket the user references, or a single ticket from the spec — then stop. Do not start another ticket.

If the user passes a ticket reference, fetch it from the issue tracker and state its title before starting. If the reference is ambiguous, ask.

Call the Skill tool with "tdd" where possible, at pre-agreed seams.

Run typechecking regularly, single test files regularly, and the full test suite once at the end.

Leave the work uncommitted in the working tree: do not commit, amend, or push. The user commits.

Then loop, at most 5 times: call the Skill tool with "code-review" to review the work, fix what it raises, and call it again on the updated work, stopping when a review raises nothing worth fixing. Fix documented-standard violations; for judgement calls, fix the ones you judge worth it and leave the rest. Leave those fixes uncommitted too.

Mark the ticket resolved in the issue tracker, and do any cleanup the tracker doc calls for (on a local markdown tracker, resolving the last ticket in a spec deletes the ticket files and renames the feature directory to `<feature-slug>-RESOLVED`). Then report that the tree is ready for the user to review and commit.
