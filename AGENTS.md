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

**The settings helpers compare and retry; they do not lock out other writers (1.4.0).** Claude
Code and editors write `settings.json` too and honour no lock, so each helper compares the file
with what it read just before replacing it, and starts again from the new content. The lock in
`blocked_folders.py` binds only runs of that script. Its ownership claim goes in a pending file
naming the file it read and the file it staged, so recovery can tell a write that landed from one
that never did. Recovery keeps a claim only on that proof and gives up the rest: guessing from the
bytes alone (old bytes back, rules common to both sides) was tried and rejected in review, since a
user restoring a backup produces the same bytes. Putting a hash in the
record itself was rejected: recovery would then lose the old record whenever the settings write
never landed. The guarantee covers edits visible at the settings path before the final compare;
an editor writing through a file it opened earlier needs that editor's cooperation.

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
