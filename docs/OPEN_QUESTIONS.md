# Open Questions

Moved from the claude-setup repo when that skill moved into dev-setup. IDs are unchanged and are never reused.

---

<a id="unk-03"></a>

## UNK-03 — verify the installed Claude Code permission behavior

**Kind:** Verification

### The question

The [current permission reference](https://code.claude.com/docs/en/permissions) documents
`Bash(cmd*)` as a broader wildcard and `Bash(cmd:*)` as equivalent to `Bash(cmd *)`.
Setup now follows that contract. The installed extension's actual prompt behavior has not
been verified in an isolated session.

### Why it matters

The docs must not treat a broader wildcard as inert. Runtime matching and extension reload
behavior can also differ by version, so documentation alone cannot establish this machine's
behavior.

### What would settle it

Write both forms into a scratch configuration, start an isolated session, and observe command
matching without changing the user's live configuration. Record the CLI and extension versions.

**Source:** gpt-6-astra — phase review pass 5, 2026-09-08; documentation checked during the
2026-09-10 adversarial review. Live permission-session verification remains open.

<a id="unk-05"></a>

## UNK-05 — does Drive sync the `Skills/claude-setup` link to another machine?

**Kind:** Verification

### The question

`bootstrap.sh` makes `Code/Skills/claude-setup` a symlink into `dev-setup/claude-setup`. That
link sits inside a synced Drive folder. Whether Google Drive skips it, copies it as a link, or
turns it into a real folder on a second machine is untested.

### Why it matters

If Drive turns it into a real folder, bootstrap on that machine refuses with the "retired repo"
message, which is then misleading. If it copies the link as it is, the absolute path may not
exist there, and bootstrap replaces it as it should.

### What would settle it

After the first bootstrap on this machine, look at `Code/Skills/claude-setup` on a second machine
before running bootstrap there, with `ls -la`.

**Source:** final review of the standards split, 2026-11-18.
