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
`blocked_folders.py` binds only runs of that script. It writes the settings, then its record; a
run that stops between them leaves its new rules unrecorded, which only over-blocks.

**Ownership recovery was tried and cut (1.4.0).** Four external review passes on a pending claim,
recovery branches, record headers and staging folders each found new rare ways for them to remove
a rule the user wrote, and each fix added machinery the next pass attacked. The happy path never
needed them. The one case the simple order gets wrong needs a crash between the two writes and
then a hand-written copy of an old rule (KI-28).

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

**The allowlist trusts the user's own repos.** `find` is allow-listed although `-delete` and
`-exec` write, and `npx` can fetch a package. The allowlist is a prompt-reduction list, not a
security boundary (`claude-setup/REFERENCE.md`), and these are the user's own projects on a
single-user machine. Both reviewers raised it again in the 2026-11-29 review; kept.

**Cloud sessions take the standards from `main`'s tip.** The cloud snippet clones the default
branch, not a pinned tag, so a merged change reaches the next cloud session with no release
step. A merge is the user's sign-off, which is the gate that matters here.

**GitHub tags the releases, not the session that merged (1.8.0).** Claude Code's cloud proxy
refuses tag pushes, by git and through the API, so a release merged from a cloud session stayed
untagged. `.github/workflows/tag-release.yml` tags `main` with the newest version in
CHANGELOG.md. A `GH_TOKEN` in the cloud environment was rejected: anyone who uses the
environment can read it, and the proxy's rule would still apply.

**Release pages come from the changelog (1.12.0).** GitHub can write notes from PR titles, but the
CHANGELOG already says more, and a page made from it needs no second text to keep true. An
existing page is never replaced, so an edit made on GitHub stays.

**Other repos call these workflows at `@main` (1.11.0).** Eleven repos need the tagging script and
eleven the gitleaks scan, and a copy in each would mean that many edits per change. Pinning a
commit was rejected for the same reason. `main` takes changes only by PR, which is the gate.
