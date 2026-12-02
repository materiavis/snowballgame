# 0018: Agent binary upload to Files AI-Output over WebDAV

**Status:** Accepted with merge of PR #164.

## Context

How do agents put binary files (`.glb` exports, previews, galleries) into Materiavis Files `AI-Output/`?

Asset agents must store their binaries in `AI-Output/kits/<kit>/` (CLAUDE.md section 15, asset-builder rule 10), never in the repo. The only route so far was the `materiavis-files-agent` MCP server. Its write tool takes a binary only as inline base64 in a single call, which fails for multi-MB batches: in #142 (about 2.9 MB) only the palette got through, so the Gate 1 gallery could not be uploaded. Owner decision (Marco, 2026-12-01, recorded on #142): allow a repo script that uploads over WebDAV with the existing `agent` account, recorded as an ADR. Source: #161 and #142.

## Decision

`tools/files/upload.py` (Python 3.12, standard library only) uploads a local folder recursively to Files:

```
python tools/files/upload.py <local-folder> AI-Output/<path>/ [--overwrite]
```

- **Account.** The existing Nextcloud account `agent` on `https://files.materiavis.ch` (same as `.mcp.json`; `NEXTCLOUD_HOST` / `NEXTCLOUD_USERNAME` override both, for the offline test). No new account, no sharing, no permission change.
- **Credential.** The app password comes only from the environment variable `NC_AGENT_APP_PASSWORD`. It is never an argument, never printed or written; every output line is scrubbed of the password and the Basic token. If it is missing, the script stops with a clear message before any request.
- **Target.** Only `AI-Output` or below. The script refuses `..`, `.`, empty segments, backslashes, `%` (pre-encoded traversal), `:` (URLs), control characters and every other root before any request; the server-side permission of `agent` is a second, independent limit. Every path segment is percent-encoded into `<host>/remote.php/dav/files/<user>/<path>`.
- **Methods.** Only `PROPFIND`, `MKCOL`, `PUT` and `GET`. The script never deletes or moves. Missing folders are created with `MKCOL` (405 means it exists). Redirects are not followed, so the `Authorization` header never goes to another host; plain `http` is refused except for `localhost`.
- **Existing files.** Same size and same SHA-256 (the remote file is downloaded and hashed only when the size matches) → `unchanged`. Different without `--overwrite` → `skipped (exists, differs)`, visible but not a failure. With `--overwrite` → replaced, `overwritten`. New → `created`. Download and hash was chosen over a stored checksum because it needs no side file and no server-specific checksum header, and kit batches are a few MB.
- **Verification.** After each `PUT` the script checks the size by `PROPFIND` and the content by re-downloading and comparing SHA-256. Any mismatch is `FAILED`.
- **Output.** One line per file and a summary. Exit code 0 only if nothing failed, 1 if a file failed, 2 if the run was refused before any upload.
- **Ignored.** Only `__pycache__` folders. Symlinked folders are not followed and are listed as skipped.
- **Tests.** `python tools/files/test_upload.py` runs the script against a local fake WebDAV server: create then unchanged, differs with and without `--overwrite`, refused targets and missing password with zero requests, a failed verification, a refused redirect, no password in any output, no `DELETE`/`MOVE` ever sent, and no delete method or credential literal in the source.
- **Who uses it.** The `asset-builder` agent (rule 10) for binaries. The Files MCP stays the route for text files and for reading. If the script fails, the agent stops and reports; it uses no other route.

## Reason

The MCP write path cannot carry multi-MB binaries, and a small stdlib script on the existing `agent` account removes that blocker without new credentials, new permissions or a server change.

## Rejected options

- **A human copies the binaries by hand for every batch:** an unplanned intervention on every asset round (CLAUDE.md section 12), and it blocks Gate 1 until someone is available.
- **Change the Files MCP server so it reads local paths:** the server lives outside this repo; it is a server change with its own review and deployment, and it would give the MCP server read access to the agent's local disk.

## Consequences

- The app password stays only in the environment variable on the owner's machine; it is never in the repo, a prompt, an issue, a PR, a commit or a log.
- The script can only add or replace files under `AI-Output/`; it cannot delete, move or share. Moving a file into `Materiavis/...` stays a human decision (CLAUDE.md section 15).
- Other agents that need to upload binaries later can use the same script; giving it to another agent means changing that agent's definition, not this ADR.
- A live check against `files.materiavis.ch` is done by the Development Manager with the real environment variable; the offline test runs in any checkout without network access.
