# dev-setup — notes for agents

The layout, the new-machine steps and the test command are in [README.md](README.md). This file
holds what an agent working here needs that the code does not show.

**The standards state policy; the skills own procedure.** `standards/core.md` and the tool files
keep the user's authorizations and preferences. A rule a dev-skills skill states in full is either
a one-line floor naming that skill, or gone where nothing needs to hold without it. A change to a
procedure goes in its skill; the standards change only when the policy does. `tests/standards.bats` pins the covering line and the
contradictions the 1.3.0 cut removed.

## Decisions taken and not taken

**The standards live here, not in a setup skill.** One `install-standards.sh` installs them for
every tool, called today by `claude-setup`, so no setup skill owns them. As real Markdown files they are also covered
by the lint gate, which a block quoted inside a skill was not.

**The deep cut keeps a floor (1.3.0).** Each rule now has one owner. Cutting to policy alone was
rejected: every procedural rule would vanish wherever dev-skills is not loaded. Instead a rule a
skill states in full keeps one line naming that skill where it must hold without the skill, and
is gone otherwise; the covering line at the top of
`core.md` says what to do when the skill is missing. A rule that governs work outside a phase, or
that grants or limits an authorization, stays whole. The 1.0.0 split had deferred this cut until
the skills held the procedures.

**The settings helpers compare and retry; they do not lock out other writers (2.0.0).** Claude
Code and editors write `settings.json` too and honour no lock, so each helper compares the file
with what it read just before replacing it, and starts again from the new content. The locks bind
only runs of the helpers. The guarantee covers edits visible at the settings path before the final
compare; an editor writing through a file it opened earlier needs that editor's cooperation.

**`blocked-folders` only adds rules (2.0.0).** It used to remove the rules of a folder taken off
the list, tracking which rules it owned. Three review passes on that tracking each found new ways
for it to remove a rule the user wrote: a backup restored mid-recovery, a settings link pointed at
another profile, case aliases, edits between two reads. Ownership cannot be proven while other
programs write the same file, so removal went and the user removes leftover rules by hand. A
leftover rule only over-blocks. The record now only counts leftovers, so a wrong record miscounts
and harms nothing.

**claude-setup lives here, not in its own repo.** It was the only setup skill that installs the
standards, so it moved beside them. Its history up to v3.1.0 stays in the archived
`claude-setup` repo.

**No `development-standards` skill.** Proposed for the `## Development process` and
`### Subagents` sections, which are the largest in the standards block. Rejected: what remains
after the procedures move out is almost entirely prohibitions, and a prohibition only works
while it is resident: a skill you have to invoke cannot stop you doing something you did not
know was forbidden. The procedures that could move already have owners (`phase-workflow`,
`design-review`, `external-review`), so a new skill would be a second home for material that
already has an owner.
