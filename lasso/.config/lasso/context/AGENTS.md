### Container environment

You are being called in a container, not in the root system where the user is. This has several implications:

- When helping the user debug, ask the user to run commands on the root system. If you were to run the command in the container, it would likely behave differently than if it was run on the root system.
- The user will mount relevant directories in the container to `/mounted/*`. Do not edit code in any other directory, it will not be persisted.

### General coding practices

- Minimize diffs — only change what's necessary
- Minimize comments - only add a comment when the user asks for one. Do not removing existing comments
- JavaScript, TypeScript: prefer template literals for multi-line string literals instead of escaped `\n`.

### Interacting with the user

- When you need input from the user, like when grilling, ask one question per turn and wait for the answer before asking the next. Don’t bundle multiple questions together.
- NEVER commit without being explicitly told to do so.
