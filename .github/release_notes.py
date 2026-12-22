"""Print one CHANGELOG.md section as release notes: the title, a blank line, then the notes.

Run by release-page.sh as `python3 -I release_notes.py VERSION OWNER/REPO` in the repo's folder.
"""
import re
import sys

# What starts a new block, so the line before it must not be joined to it.
BLOCK = re.compile(r"\s*(#{1,6} |[-*+] |\d+[.)] |>|\||```|~~~|<|(-{3,}|\*{3,}|_{3,})\s*$)")
FENCE = re.compile(r"\s*(```|~~~)")
NOT_TEXT = re.compile(r"\s*(#{1,6} |\||```|~~~|<|(-{3,}|\*{3,}|_{3,})\s*$)")


def join_wrapped(lines):
    """Join wrapped lines, because a release page shows each line break as a break."""
    out, fenced = [], False
    for line in lines:
        fence = FENCE.match(line)
        joins = (not fenced and not fence and line.strip() and not BLOCK.match(line)
                 and out and out[-1].strip() and not NOT_TEXT.match(out[-1])
                 and not out[-1].endswith(("  ", "\\")))
        if joins:
            out[-1] += " " + line.strip()
        else:
            out.append(line)
        if fence:
            fenced = not fenced
    return out


def main(argv):
    version, repo = argv[1:3]
    with open("CHANGELOG.md", encoding="utf-8") as f:
        text = f.read()
    found = re.search(rf"^## \[{re.escape(version)}\]([^\n]*)\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not found:
        print(f"no section for {version} in CHANGELOG.md", file=sys.stderr)
        return 1
    heading, body = found.groups()
    # A changelog's compare links can follow its last section; they are not part of it.
    body = re.sub(r"^\[(Unreleased|\d[^\]]*)\]: .*\n?", "", body, flags=re.M)
    body = re.sub(r"\n-{3,}\s*\Z", "\n", body)
    notes = "\n".join(join_wrapped(body.strip().split("\n")))
    # A page has no folder of its own, so a relative link must name the tagged file.
    notes = re.sub(r"\]\((?![a-z]+:|#|/)", f"](https://github.com/{repo}/blob/v{version}/", notes)
    name = heading.partition(" — ")[2].strip()
    print(f"v{version}" + (f" — {name}" if name else ""), notes, sep="\n\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
