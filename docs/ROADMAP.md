# ROADMAP

<!-- Vocabulary: use "Done" (never "Implemented"). Status terms: Done | In Progress | Planned | Blocked. -->

**What's next.** This file holds only work that has not happened yet, at index level. It does
not describe what shipped or how the code works today.

| Looking for | Read |
| ------------- | ------ |
| Detail on an open bug | [KNOWN_ISSUES.md](KNOWN_ISSUES.md) |
| Detail on a candidate enhancement | [ENHANCEMENTS.md](ENHANCEMENTS.md) |
| Detail on an open question | [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md) |
| What already shipped | [CHANGELOG.md](../CHANGELOG.md) |
| How the code works now | [README.md](../README.md) |
| Ideas considered and dropped | "Decisions taken and not taken" in [AGENTS.md](../AGENTS.md) |

The tables below are **pointers, not summaries** — ID, title, rating, link. Nothing is
described twice.

An item's whole life is a move: it enters here and its supporting file together, and on
completion is deleted from both, with the record written into the CHANGELOG release being
prepared, or `[Unreleased]` where none is. IDs are never reused. Nothing here looks backward —
completed phases are CHANGELOG releases.

**Last Updated**: 2026-11-26

## Status

The setup programme's next steps are moving `install-standards.sh`'s inline Python into a
module, then Codex and Antigravity parity. The rest of the queue is small fixes to bootstrap and
`claude-setup`.

## Known Issues

Most severe first, and within a severity the most likely first. Both scales and full detail in [KNOWN_ISSUES.md](KNOWN_ISSUES.md).

| ID | Issue | Likelihood | Severity |
| ---- | ------- | ---------- | ---------- |
| [KI-25](KNOWN_ISSUES.md#ki-25) | Retire-local-plugins refuses once the account sync keeps an older copy | Almost Always | High |
| [KI-07](KNOWN_ISSUES.md#ki-07) | A new target's staged copy can be read or replaced before it is published | Rare | High |
| [KI-05](KNOWN_ISSUES.md#ki-05) | Install-standards.sh has edge cases at the target and in file modes | Rare | High |
| [KI-03](KNOWN_ISSUES.md#ki-03) | The private-folder helper still reports "no folders are blocked" when it cannot know | Likely | Medium |
| [KI-16](KNOWN_ISSUES.md#ki-16) | A deny rule added by hand between runs makes the next run rewrite both files | Likely | Medium |
| [KI-24](KNOWN_ISSUES.md#ki-24) | Some plugin-helper tests cannot see the failure they name | Likely | Medium |
| [KI-21](KNOWN_ISSUES.md#ki-21) | Retire-local-plugins trusts its inputs in several edge cases | Rare | Medium |
| [KI-22](KNOWN_ISSUES.md#ki-22) | One bad server entry in plugin.json hides the rest of the list | Rare | Medium |
| [KI-23](KNOWN_ISSUES.md#ki-23) | The cloud snippet's staging file and file join have edge cases | Rare | Medium |
| [KI-04](KNOWN_ISSUES.md#ki-04) | ROADMAP promises definitions and a queue it does not have | Almost always | Low |
| [KI-06](KNOWN_ISSUES.md#ki-06) | Bootstrap calls any osv-scanner that fails its probe old | Rare | Low |
| [KI-12](KNOWN_ISSUES.md#ki-12) | The settings helpers trust every writer to the folders they use | Rare | Low |
| [KI-13](KNOWN_ISSUES.md#ki-13) | The settings helpers drop a settings file's group, ACL and extended attributes | Rare | Low |
| [KI-14](KNOWN_ISSUES.md#ki-14) | Step 2's quiet check accepts NaN and can block on a FIFO | Rare | Low |
| [KI-15](KNOWN_ISSUES.md#ki-15) | A stopped run, then a hand-written copy of an old rule, can lose that copy | Rare | Low |
| [KI-18](KNOWN_ISSUES.md#ki-18) | The exit-1 wording and the rerun advice overstate what happened | Rare | Low |
| [KI-19](KNOWN_ISSUES.md#ki-19) | A line-break character inside a list line splits it in two | Rare | Low |
| [KI-08](KNOWN_ISSUES.md#ki-08) | The Python isolation test misses the --adopt path | Rare | Low |
| [KI-20](KNOWN_ISSUES.md#ki-20) | Bootstrap leaves a dangling Codex link once drawio moves out of Skills | Rare | Low |

## Enhancements

Highest priority first. Priority definitions and full detail in [ENHANCEMENTS.md](ENHANCEMENTS.md).

| ID | Enhancement | Priority | Effort |
| ---- | ------------- | ---------- | -------- |
| [ENH-18](ENHANCEMENTS.md#enh-18) | Print the Communication section for the claude.ai Instructions box | Low | ~1 hour |
| [ENH-16](ENHANCEMENTS.md#enh-16) | Close the last gaps in the standards and bootstrap tests | Low | ~1 hour |
| [ENH-17](ENHANCEMENTS.md#enh-17) | Make the mode tests prove work was done, and isolate the tests' own Python | Low | ~1 hour |
| [ENH-14](ENHANCEMENTS.md#enh-14) | Make the leak tests fail when their nested setup fails | Low | ~1 hour |
| [ENH-11](ENHANCEMENTS.md#enh-11) | Reconcile an existing global markdownlint config instead of skipping it | Low | ~1 hour |

## Open Questions

Decisions first, then verification gaps, then accepted risks. Kind definitions and the
reasoning behind each in [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md).

| ID | Question | Kind |
| ---- | ---------- | ------ |
| [UNK-03](OPEN_QUESTIONS.md#unk-03) | Verify the installed Claude Code permission behavior | Verification |
| [UNK-05](OPEN_QUESTIONS.md#unk-05) | Does Drive sync the `Skills/claude-setup` link to another machine? | Verification |
