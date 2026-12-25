---
name: implement
description: "Implement a piece of work based on a spec or set of tickets."
disable-model-invocation: true
---

Implement the work described by the user in the spec or tickets.

If the user passes a ticket reference, fetch it from the issue tracker and state its title before starting. If the reference is ambiguous, ask.

Call the Skill tool with "tdd" where possible, at pre-agreed seams.

Run typechecking regularly, single test files regularly, and the full test suite once at the end.

Leave the work uncommitted in the working tree: do not commit, amend, or push. The user commits.

Then call the Skill tool with "code-review" to review the work, and fix what it raises. Leave those fixes uncommitted too.

Mark the ticket resolved in the issue tracker, and do any cleanup the tracker doc calls for (on a local markdown tracker, resolving the last ticket in a spec deletes the ticket files). Then report that the tree is ready for the user to review and commit.
