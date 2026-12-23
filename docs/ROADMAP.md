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
| How the code works now | [README.md](../README.md), [AGENTS.md](../AGENTS.md) |
| Ideas considered and dropped | "Decisions taken and not taken" in [AGENTS.md](../AGENTS.md) |

The tables below are **pointers, not summaries** — ID, title, rating, link. Nothing is
described twice.

An item's whole life is a move: it enters here and its supporting file together, and on
completion is deleted from both, with the record written into the CHANGELOG release being
prepared, or `[Unreleased]` where none is. An
item dropped rather than built moves to "Decisions taken and not taken". IDs are never
reused. Nothing here looks backward — completed phases are CHANGELOG releases.

**Last Updated**: 2026-12-22 (KI-34 and KI-35 filed from a security review of the whole repo)

## Status

Plugins now come from the claude.ai account on both Macs. Next are Codex and
Antigravity setup. The rest is edge cases,
grouped by the script they touch.

## Known Issues

Most severe first, and within a severity the most likely first. Both scales and full detail in [KNOWN_ISSUES.md](KNOWN_ISSUES.md).

| ID | Issue | Likelihood | Severity |
| ---- | ------- | ---------- | ---------- |
| [KI-27](KNOWN_ISSUES.md#ki-27) | install-standards.sh and install-link.sh can lose an atomic replace | Rare | High |
| [KI-28](KNOWN_ISSUES.md#ki-28) | Edge cases in the settings helpers | Rare | High |
| [KI-29](KNOWN_ISSUES.md#ki-29) | The private-folder list can be split or misread | Rare | High |
| [KI-30](KNOWN_ISSUES.md#ki-30) | Edge cases in the plugin helpers and the cloud setup snippet | Rare | High |
| [KI-34](KNOWN_ISSUES.md#ki-34) | The cloud setup snippet runs the hooks of any repo that is cloned | Rare | High |
| [KI-35](KNOWN_ISSUES.md#ki-35) | The gitleaks hook and workflow pass some committed secrets | Rare | High |
| [KI-31](KNOWN_ISSUES.md#ki-31) | Edge cases in bootstrap.sh's environment | Rare | Medium |
| [KI-32](KNOWN_ISSUES.md#ki-32) | install-standards.sh keeps Python inside the shell script | Almost Always | Low |
| [KI-33](KNOWN_ISSUES.md#ki-33) | Gaps in the dev-setup test suites | Likely | Low |

## Enhancements

Highest priority first. Priority definitions and full detail in [ENHANCEMENTS.md](ENHANCEMENTS.md).

| ID | Enhancement | Priority | Effort |
| ---- | ------------- | ---------- | -------- |
| [ENH-18](ENHANCEMENTS.md#enh-18) | Print the Communication section for the claude.ai Instructions box | Low | ~1 hour |

## Open Questions

Decisions first, then verification gaps, then accepted risks. Kind definitions and the
reasoning behind each in [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md).

| ID | Question | Kind |
| ---- | ---------- | ------ |
