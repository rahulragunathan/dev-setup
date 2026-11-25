# dev-setup — notes for agents

The layout, the new-machine steps and the test command are in [README.md](README.md). This file
holds what an agent working here needs that the code does not show.

**The standards state policy; the skills own procedure.** `standards/core.md` and the tool files
keep the user's authorizations and preferences, plus a one-line floor naming the skill for each
rule a dev-skills skill states in full. A change to a procedure goes in its skill; the standards
change only when the policy does. `tests/standards.bats` pins the covering line and the
contradictions the 1.3.0 cut removed.

## Decisions taken and not taken

**The standards live here, not in a setup skill.** Every tool installs them through one
`install-standards.sh`, so no setup skill owns them. As real Markdown files they are also covered
by the lint gate, which a block quoted inside a skill was not.

**The deep cut keeps a floor (1.3.0).** Each rule now has one owner. Cutting to policy alone was
rejected: every procedural rule would vanish wherever dev-skills is not loaded. Instead a rule a
skill states in full keeps one line naming that skill, and the covering line at the top of
`core.md` says what to do when the skill is missing. A rule that governs work outside a phase, or
that grants or limits an authorization, stays whole. The 1.0.0 split had deferred this cut until
the skills held the procedures.

**claude-setup lives here, not in its own repo.** It was the only setup skill that installs the
standards, so it moved beside them. Its history up to v3.1.0 stays in the archived
`claude-setup` repo.

**No `development-standards` skill.** Proposed for the `## Development process` and
`### Subagents` sections, which are the largest in the standards block. Rejected: what remains
after the procedures move out is almost entirely prohibitions, and a prohibition only works
while it is resident: a skill you have to invoke cannot stop you doing something you did not
know was forbidden. The procedures that could move already have owners (`phase-workflow`,
`design-review`, `external-review`), so a new skill would be a third home for material that
has two.
