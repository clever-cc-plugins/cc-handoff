---
name: handoff-install
description: Add handoff support to the current project. Use when the user says install handoff, set up handoff, add handoff to this project, or enable handoff.
disable-model-invocation: true
allowed-tools: Read, Edit, Write, Grep
---

# Install Handoff Support

Read `../_shared/learnings-protocol.md` and follow its **Recall** section.

Add the following section to the project's CLAUDE.md. Place it after existing sections,
before any Reference Documents section if one exists.

## Section to add

```
## Handoff

Before ending a session, the user may invoke `/handoff` to create a machine-transfer summary.
On session start, a plugin hook automatically checks for HANDOFF.md and loads its contents into
context. When the user wants to continue that work, delete the file, continue from where it left
off, and let the user know context was restored. In an unrelated session, leave the file in place.
```

## Rules

- If CLAUDE.md does not exist, tell the user and stop. Handoff depends on a working project config.
- If a Handoff section already exists in CLAUDE.md, tell the user and stop.
- After adding the section, confirm what was changed.
- Finally, ask: "Did this meet your expectations? If not, tell me what to change."
- If the user provides a correction, read `../_shared/learnings-protocol.md` and record it per its **Writing** section (tag `[cc-handoff:handoff-install]`, source `corrected`), then follow its **Confirming** section.
