# Enhancements

Candidate work, highest priority first. [ROADMAP.md](ROADMAP.md) carries the one-line index;
this file carries enough detail to pick an item up without digging.

Each entry has a stable ID — use it in branch names (`feature/enh-01-<slug>`) and in the
CHANGELOG entry that closes it. How an entry enters, ships or is dropped is in
[ROADMAP.md](ROADMAP.md).

## Priority

`roadmap.py check` reads these levels, in row order, from the template bundled with
`project-docs`. In a project's own copy this table is for reading: editing it changes nothing.

Priority is about value, not urgency. Effort is a rough estimate — a session, or days.

| Level | Means |
| ------- | ------- |
| **High** | Closes a gap hit during real use. |
| **Medium** | Worth doing when the area is already open. Removes a sharp edge or a duplication. |
| **Low** | Tidying. Do it while passing through. |

---

<a id="enh-18"></a>

## ENH-18 — Print the Communication section for the claude.ai Instructions box

**Priority:** Low · **Effort:** ~1 hour
**Where:** [SKILL.md](../claude-setup/SKILL.md) — `### 4b. The standards and gitleaks in cloud sessions`

### What It Is

Have `claude-setup` print the standards' Communication section, ready to paste into the
claude.ai profile's Instructions box, so chats on claude.ai follow the same writing rules.

### Why It Matters

Cloud Code sessions get the standards through their setup script (1.5.0); claude.ai chats
still get none.

### Notes For The Work

The part of ENH-15 that 1.5.0 did not do. Extract the section from `standards/core.md` by its
heading, so the text has one home. Kept in the 2026-11-29 roadmap reset at the user's request.

**Source:** gpt-6.2-astra:high — plan review (C-19), plugins-from-account phase, 2026-11-28.
