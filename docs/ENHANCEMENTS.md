# Enhancements

Moved from localclaude at `7d7272d` when this skill got its own repo. IDs are unchanged and are never reused.

---

<a id="enh-11"></a>

## ENH-11 — reconcile an existing global markdownlint config instead of skipping it

**Priority:** Low · **Effort:** ~1 hour
**Where:** [bootstrap.sh](../bootstrap.sh) — `[ -e "$HOME/.markdownlint.jsonc" ] ||`

### What it is

Step 3b writes `~/.markdownlint.jsonc` only when the file is absent. A machine with an existing
config keeps it, so the four rules the step says "have to be set" are not set, and a re-run
reports success.

### Why it matters

Same class as the standards block: the skill is supposed to bring a stale machine up to the
current standard, and here it silently does not. The consequence is mild — lint findings that
disagree with the house style — but the pattern is the one this skill exists to avoid.

### Notes for the work

Merge the four required keys into an existing config, preserving unrelated rules, the same way
step 2 merges `settings.json`.

**Source:** gpt-6-astra — phase review pass 5, 2026-09-08.
