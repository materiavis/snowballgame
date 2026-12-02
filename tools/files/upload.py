"""Upload a local folder to Materiavis Files (Nextcloud) under AI-Output/ over WebDAV.

Usage:
    python tools/files/upload.py <local-folder> <remote-path> [--overwrite]

Example:
    python tools/files/upload.py out/ AI-Output/kits/rocks/

Why this exists: the materiavis-files-agent MCP write tool only takes binaries as
inline base64 in one call, which fails for multi-MB batches (#142). Decision and
limits: docs/adr/0018-agent-binary-upload.md.

Rules this script enforces itself (on top of the server-side permissions):
- The password comes only from the environment variable NC_AGENT_APP_PASSWORD.
  It is never an argument and never printed; every message is scrubbed.
- The remote path must be AI-Output or below it. Anything else is refused before
  any request is sent.
- Only PROPFIND, MKCOL, PUT and GET are sent. The script never deletes or moves.
- An existing remote file is replaced only with --overwrite and only if it differs.
- Every PUT is verified (size by PROPFIND, content by re-download and SHA-256).

Exit codes: 0 nothing failed, 1 at least one file FAILED, 2 refused before upload.

Server and user default to the MCP config in .mcp.json and can be overridden with
NEXTCLOUD_HOST and NEXTCLOUD_USERNAME (used by the offline test).
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from dataclasses import dataclass

DEFAULT_HOST = "https://files.materiavis.ch"
DEFAULT_USER = "agent"
PASSWORD_ENV = "NC_AGENT_APP_PASSWORD"
ALLOWED_ROOT = "AI-Output"
IGNORED_DIRS = frozenset({"__pycache__"})
TIMEOUT_SECONDS = 120
CHUNK_BYTES = 1024 * 1024
LOCAL_HOSTS = frozenset({"localhost", "127.0.0.1", "::1"})
DAV_NS = "{DAV:}"
PROPFIND_BODY = (
    b'<?xml version="1.0" encoding="utf-8"?>'
    b'<d:propfind xmlns:d="DAV:"><d:prop>'
    b"<d:getcontentlength/><d:resourcetype/>"
    b"</d:prop></d:propfind>"
)


class Refused(Exception):
    """Raised before any request is sent; the run stops with exit code 2."""


class UploadError(Exception):
    """A single file or folder failed; the run continues and exits 1."""


# --- secret handling ---------------------------------------------------------

_secrets: list[str] = []


def scrub(text: str) -> str:
    # Every line goes through here, so neither the password nor the Basic token
    # derived from it can reach stdout or stderr, even inside an exception text.
    for secret in _secrets:
        if secret:
            text = text.replace(secret, "***")
    return text


def out(line: str) -> None:
    print(scrub(line), flush=True)


def err(line: str) -> None:
    print(scrub(line), file=sys.stderr, flush=True)


# --- path checks (no network) --------------------------------------------------


def normalise_target(raw: str) -> list[str]:
    """Return the remote path segments, or raise Refused if it leaves AI-Output."""
    if not raw or raw.strip() != raw:
        raise Refused("remote path is empty or has surrounding whitespace")
    if "\\" in raw:
        raise Refused("remote path must use '/' only (backslash found)")
    if "%" in raw:
        # Segments are percent-encoded by the script; a '%' here could only be an
        # attempt at pre-encoded traversal such as %2e%2e.
        raise Refused("remote path must not contain '%'")
    if any(ord(ch) < 32 or ord(ch) == 127 for ch in raw):
        raise Refused("remote path contains control characters")
    if ":" in raw:
        raise Refused("remote path must be a path below AI-Output, not a URL")
    path = raw
    if path.startswith("/"):
        path = path[1:]
    if path.endswith("/"):
        path = path[:-1]
    segments = path.split("/")
    for segment in segments:
        if segment in ("", ".", ".."):
            raise Refused("remote path has an empty, '.' or '..' segment")
    if segments[0] != ALLOWED_ROOT:
        raise Refused(f"remote path must be {ALLOWED_ROOT} or below it")
    return segments


def check_relative_segments(segments: list[str]) -> None:
    for segment in segments:
        if segment in ("", ".", "..") or "\x00" in segment or "/" in segment:
            raise UploadError("local path has an unusable name segment")


def check_host(host: str) -> str:
    parsed = urllib.parse.urlsplit(host)
    if parsed.scheme not in ("https", "http") or not parsed.hostname:
        raise Refused("NEXTCLOUD_HOST must be an http(s) URL")
    if parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise Refused("NEXTCLOUD_HOST must not contain credentials, query or fragment")
    if parsed.scheme == "http" and parsed.hostname not in LOCAL_HOSTS:
        # Basic auth over plain http would expose the password on the wire.
        raise Refused("NEXTCLOUD_HOST must use https (http only for localhost)")
    return host.rstrip("/")


# --- WebDAV client --------------------------------------------------------------


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    # urllib would resend the Authorization header to the redirect target, which
    # may be another host. A WebDAV endpoint has no reason to redirect.
    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: ANN001
        raise urllib.error.HTTPError(req.full_url, code, "redirect refused", headers, fp)


@dataclass
class RemoteEntry:
    is_dir: bool
    size: int | None


class Dav:
    def __init__(self, host: str, user: str, password: str) -> None:
        self._base = f"{host}/remote.php/dav/files/{urllib.parse.quote(user, safe='')}"
        token = base64.b64encode(f"{user}:{password}".encode()).decode("ascii")
        _secrets.append(token)
        self._auth = f"Basic {token}"
        self._opener = urllib.request.build_opener(_NoRedirect())

    def __repr__(self) -> str:
        return "Dav(<redacted>)"

    def url(self, segments: list[str]) -> str:
        return self._base + "/" + "/".join(urllib.parse.quote(s, safe="") for s in segments)

    def _open(self, method: str, segments: list[str], data=None, headers=None):  # noqa: ANN001
        all_headers = {"Authorization": self._auth}
        if headers:
            all_headers.update(headers)
        request = urllib.request.Request(
            self.url(segments), data=data, headers=all_headers, method=method
        )
        return self._opener.open(request, timeout=TIMEOUT_SECONDS)

    def stat(self, segments: list[str]) -> RemoteEntry | None:
        try:
            with self._open(
                "PROPFIND",
                segments,
                data=PROPFIND_BODY,
                headers={"Depth": "0", "Content-Type": "application/xml; charset=utf-8"},
            ) as response:
                if response.status != 207:
                    raise UploadError(f"PROPFIND returned {response.status}")
                body = response.read()
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            raise UploadError(f"PROPFIND returned {error.code}") from None
        root = ET.fromstring(body)
        prop = root.find(f".//{DAV_NS}prop")
        if prop is None:
            raise UploadError("PROPFIND answer has no properties")
        resource_type = prop.find(f"{DAV_NS}resourcetype")
        is_dir = resource_type is not None and resource_type.find(f"{DAV_NS}collection") is not None
        length = prop.find(f"{DAV_NS}getcontentlength")
        size = int(length.text) if length is not None and length.text else None
        return RemoteEntry(is_dir=is_dir, size=size)

    def mkcol(self, segments: list[str]) -> None:
        try:
            with self._open("MKCOL", segments) as response:
                if response.status not in (200, 201):
                    raise UploadError(f"MKCOL returned {response.status}")
        except urllib.error.HTTPError as error:
            if error.code == 405:  # folder already exists
                return
            raise UploadError(f"MKCOL returned {error.code}") from None

    def put(self, segments: list[str], local_path: str, size: int) -> None:
        try:
            with open(local_path, "rb") as handle:
                with self._open(
                    "PUT",
                    segments,
                    data=handle,
                    headers={
                        "Content-Length": str(size),
                        "Content-Type": "application/octet-stream",
                    },
                ) as response:
                    if response.status not in (200, 201, 204):
                        raise UploadError(f"PUT returned {response.status}")
        except urllib.error.HTTPError as error:
            raise UploadError(f"PUT returned {error.code}") from None

    def sha256(self, segments: list[str]) -> tuple[str, int]:
        digest = hashlib.sha256()
        total = 0
        try:
            with self._open("GET", segments) as response:
                while chunk := response.read(CHUNK_BYTES):
                    digest.update(chunk)
                    total += len(chunk)
        except urllib.error.HTTPError as error:
            raise UploadError(f"GET returned {error.code}") from None
        return digest.hexdigest(), total


# --- upload run -----------------------------------------------------------------


def local_sha256(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        while chunk := handle.read(CHUNK_BYTES):
            digest.update(chunk)
    return digest.hexdigest()


def collect_files(folder: str) -> tuple[list[tuple[str, list[str]]], list[str]]:
    """Return (files as (local path, relative segments), symlinked folders not followed)."""
    files: list[tuple[str, list[str]]] = []
    not_followed: list[str] = []
    for current, dirs, names in os.walk(folder, followlinks=False):
        dirs.sort()
        kept = []
        for name in dirs:
            full = os.path.join(current, name)
            if name in IGNORED_DIRS:
                continue
            if os.path.islink(full):
                not_followed.append(os.path.relpath(full, folder).replace(os.sep, "/"))
                continue
            kept.append(name)
        dirs[:] = kept
        for name in sorted(names):
            full = os.path.join(current, name)
            rel = os.path.relpath(full, folder)
            files.append((full, rel.split(os.sep)))
    return files, not_followed


class Uploader:
    def __init__(self, dav: Dav, target: list[str], overwrite: bool) -> None:
        self.dav = dav
        self.target = target
        self.overwrite = overwrite
        self._known_dirs: set[tuple[str, ...]] = {(ALLOWED_ROOT,)}

    def ensure_dir(self, segments: list[str]) -> None:
        # MKCOL each missing level from AI-Output down; 405 means it exists.
        for depth in range(1, len(segments) + 1):
            key = tuple(segments[:depth])
            if key in self._known_dirs:
                continue
            self.dav.mkcol(list(key))
            self._known_dirs.add(key)

    def verify(self, remote: list[str], size: int, digest: str) -> None:
        entry = self.dav.stat(remote)
        if entry is None or entry.is_dir:
            raise UploadError("verify: file not found after PUT")
        if entry.size is not None and entry.size != size:
            raise UploadError(f"verify: remote size {entry.size} != local size {size}")
        remote_digest, remote_size = self.dav.sha256(remote)
        if remote_size != size or remote_digest != digest:
            raise UploadError("verify: remote content differs from local file after PUT")

    def upload_one(self, local_path: str, rel: list[str]) -> str:
        check_relative_segments(rel)
        remote = self.target + rel
        size = os.path.getsize(local_path)
        digest = local_sha256(local_path)
        entry = self.dav.stat(remote)
        if entry is not None and entry.is_dir:
            raise UploadError("remote path is a folder")
        if entry is not None:
            # Same size is checked first so a different file costs no download;
            # equal size is then confirmed by downloading and hashing.
            same = entry.size == size and self.dav.sha256(remote) == (digest, size)
            if same:
                return "unchanged"
            if not self.overwrite:
                return "skipped (exists, differs)"
        self.ensure_dir(remote[:-1])
        self.dav.put(remote, local_path, size)
        self.verify(remote, size, digest)
        return "overwritten" if entry is not None else "created"


def run(folder: str, target_raw: str, overwrite: bool) -> int:
    target = normalise_target(target_raw)
    if not os.path.isdir(folder):
        raise Refused(f"local folder not found: {folder}")
    host = check_host(os.environ.get("NEXTCLOUD_HOST") or DEFAULT_HOST)
    user = os.environ.get("NEXTCLOUD_USERNAME") or DEFAULT_USER
    password = os.environ.get(PASSWORD_ENV)
    if not password:
        raise Refused(
            f"environment variable {PASSWORD_ENV} is not set; "
            "set it on this machine (never in the repo or a prompt) and run again"
        )
    _secrets.append(password)

    dav = Dav(host, user, password)
    uploader = Uploader(dav, target, overwrite)
    files, not_followed = collect_files(folder)
    remote_root = "/".join(target)
    out(f"Uploading {len(files)} file(s) to {remote_root}/ on {host}")

    counts: dict[str, int] = {}
    for rel in not_followed:
        out(f"skipped (symlinked folder not followed)  {rel}/")
        counts["skipped"] = counts.get("skipped", 0) + 1
    try:
        uploader.ensure_dir(target)
    except (UploadError, urllib.error.URLError, OSError) as error:
        err(f"FAILED  {remote_root}/  ({error})")
        return 1
    for local_path, rel in files:
        shown = "/".join(rel)
        try:
            result = uploader.upload_one(local_path, rel)
        except (UploadError, urllib.error.URLError, OSError, ET.ParseError, ValueError) as error:
            result = f"FAILED ({type(error).__name__}: {error})"
        out(f"{result}  {shown}")
        key = result.split(" ")[0]
        counts[key] = counts.get(key, 0) + 1

    summary = ", ".join(
        f"{counts.get(k, 0)} {k}" for k in ("created", "overwritten", "unchanged", "skipped", "FAILED")
    )
    out(f"Summary: {summary}")
    return 1 if counts.get("FAILED") else 0


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(errors="backslashreplace")
        sys.stderr.reconfigure(errors="backslashreplace")
    parser = argparse.ArgumentParser(
        description="Upload a local folder to Materiavis Files under AI-Output/ (WebDAV)."
    )
    parser.add_argument("folder", help="local folder; every file in it is uploaded recursively")
    parser.add_argument("target", help="remote folder, AI-Output or below, e.g. AI-Output/kits/rocks/")
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="replace remote files whose content differs (default: skip them)",
    )
    args = parser.parse_args(argv)
    try:
        return run(args.folder, args.target, args.overwrite)
    except Refused as error:
        err(f"Refused: {error}")
        return 2
    except KeyboardInterrupt:
        err("Interrupted")
        return 1
    except Exception as error:  # noqa: BLE001 - print scrubbed, never a raw traceback
        err(f"FAILED: {type(error).__name__}: {error}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
