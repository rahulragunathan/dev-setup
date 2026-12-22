#!/usr/bin/env bats
#
# .github/release-page.sh and release_notes.py, which make a release page from a CHANGELOG section.
# A fake gh records what would be published. Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SCRIPT="$(dirname "$here")/.github/release-page.sh"
  mkdir "$TEST_TMP/bin"
  cat > "$TEST_TMP/bin/gh" <<'S'
#!/bin/bash
case "$1 $2" in
  "release view") exit "${FAKE_VIEW:-1}" ;;
  "release create") printf '%s\n' "$@" > "$TEST_TMP/args"; cat > "$TEST_TMP/notes"; exit "${FAKE_CREATE:-0}" ;;
esac
S
  chmod +x "$TEST_TMP/bin/gh"
  export PATH="$TEST_TMP/bin:$PATH" GITHUB_REPOSITORY=me/r
  cd "$TEST_TMP"
  cat > CHANGELOG.md <<'S'
# Changelog

## [Unreleased]

## [1.2.0] - 2026-02-02 — Two words

### Added

- **A bold item** that wraps
  onto a second line, with a [link](docs/A.md#x) and a [site](https://example.com/a).
  - A nested item.
- Another item.

A paragraph that
wraps.

```text
kept
as is
```

| a | b |
| --- | --- |
| 1 | 2 |

---

## [1.1.0] - 2026-01-01

- Older.

## Reference

[1.1.0]: https://example.com/old
S
}

teardown() { cd /; [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

@test "the page holds one section, with wrapped lines joined and links that work" {
  # Fails if a wrapped line keeps its break, which GitHub shows as a line break; if a list, table
  # or code block is joined; if a relative link is left as it is; or if another section leaks in.
  run bash "$SCRIPT" 1.2.0
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  diff "$TEST_TMP/notes" - <<'S'
### Added

- **A bold item** that wraps onto a second line, with a [link](https://github.com/me/r/blob/v1.2.0/docs/A.md#x) and a [site](https://example.com/a).
  - A nested item.
- Another item.

A paragraph that wraps.

```text
kept
as is
```

| a | b |
| --- | --- |
| 1 | 2 |
S
}

@test "the page is titled with the version and the release's name, on an existing tag" {
  # Fails if the title loses the name after the date, or gh may create the tag itself.
  bash "$SCRIPT" 1.2.0
  grep -qx 'v1.2.0 — Two words' "$TEST_TMP/args" && grep -qx -- '--verify-tag' "$TEST_TMP/args" || { cat "$TEST_TMP/args"; false; }
  bash "$SCRIPT" 1.1.0
  grep -A1 -x -- '--title' "$TEST_TMP/args" | grep -qx 'v1.1.0' || { cat "$TEST_TMP/args"; false; }
  [ "$(cat "$TEST_TMP/notes")" = "- Older." ] || { cat "$TEST_TMP/notes"; false; }
}

@test "an existing page is left alone" {
  # Fails if a rerun replaces a page, which would lose an edit made on GitHub.
  FAKE_VIEW=0 run bash "$SCRIPT" 1.2.0
  [ "$status" -eq 0 ] && [ ! -e "$TEST_TMP/args" ] || { echo "$output"; false; }
}

@test "a page that cannot be made is a failure" {
  # Fails if a missing version or a refused request leaves the workflow green.
  run bash "$SCRIPT" 9.9.9
  [ "$status" -ne 0 ] && [ ! -e "$TEST_TMP/args" ] || { echo "$status: $output"; false; }
  FAKE_CREATE=1 run bash "$SCRIPT" 1.2.0
  [ "$status" -ne 0 ] || false
}
