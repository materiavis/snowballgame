"""Offline tests for tools/files/upload.py against a local fake WebDAV server.

Run: python tools/files/test_upload.py
Stdlib only. Never contacts files.materiavis.ch: NEXTCLOUD_HOST points to 127.0.0.1.
"""

from __future__ import annotations

import base64
import os
import re
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "upload.py")
USER = "agent"
# Recognisable fake password; the tests assert it never shows up in any output.
FAKE_PASSWORD = "FAKE-pw-7f3a9c-DO-NOT-PRINT"
FAKE_TOKEN = base64.b64encode(f"{USER}:{FAKE_PASSWORD}".encode()).decode("ascii")
DAV_PREFIX = f"/remote.php/dav/files/{USER}/"


class FakeDav:
    """In-memory WebDAV store shared by the handler threads."""

    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.files: dict[str, bytes] = {}
        self.dirs: set[str] = {"AI-Output"}
        self.requests: list[tuple[str, str]] = []
        self.all_methods: set[str] = set()
        self.truncate_puts = False
        self.redirect_propfind = False

    def reset_requests(self) -> None:
        with self.lock:
            self.requests.clear()


def make_handler(store: FakeDav):
    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *args) -> None:  # keep test output clean
            pass

        def _path(self) -> str | None:
            raw = urllib.parse.urlsplit(self.path).path
            if not raw.startswith(DAV_PREFIX):
                return None
            return urllib.parse.unquote(raw[len(DAV_PREFIX) :]).rstrip("/")

        def _reply(self, code: int, body: bytes = b"", headers: dict | None = None) -> None:
            self.send_response(code)
            for key, value in (headers or {}).items():
                self.send_header(key, value)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if body:
                self.wfile.write(body)

        def _body(self) -> bytes:
            length = int(self.headers.get("Content-Length") or 0)
            return self.rfile.read(length) if length else b""

        def _handle(self) -> None:
            with store.lock:
                store.requests.append((self.command, self.path))
                store.all_methods.add(self.command)
            body = self._body()
            if self.headers.get("Authorization") != f"Basic {FAKE_TOKEN}":
                self._reply(401)
                return
            path = self._path()
            if path is None:
                self._reply(404)
                return
            parent = path.rsplit("/", 1)[0] if "/" in path else ""
            with store.lock:
                if self.command == "PROPFIND":
                    if store.redirect_propfind:
                        self._reply(301, headers={"Location": "http://127.0.0.1:1/elsewhere"})
                    elif path in store.dirs:
                        self._reply(207, self._multistatus(None))
                    elif path in store.files:
                        self._reply(207, self._multistatus(len(store.files[path])))
                    else:
                        self._reply(404)
                elif self.command == "MKCOL":
                    if path in store.dirs or path in store.files:
                        self._reply(405)
                    elif parent not in store.dirs:
                        self._reply(409)
                    else:
                        store.dirs.add(path)
                        self._reply(201)
                elif self.command == "PUT":
                    if parent not in store.dirs or path in store.dirs:
                        self._reply(409)
                        return
                    existed = path in store.files
                    store.files[path] = body[:-1] if store.truncate_puts and body else body
                    self._reply(204 if existed else 201)
                elif self.command == "GET":
                    if path in store.files:
                        self._reply(200, store.files[path])
                    else:
                        self._reply(404)
                else:
                    self._reply(405)

        @staticmethod
        def _multistatus(size: int | None) -> bytes:
            if size is None:
                prop = "<d:resourcetype><d:collection/></d:resourcetype>"
            else:
                prop = f"<d:resourcetype/><d:getcontentlength>{size}</d:getcontentlength>"
            return (
                '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:"><d:response>'
                f"<d:href>x</d:href><d:propstat><d:prop>{prop}</d:prop>"
                "<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>"
            ).encode()

        # Every method, including ones the script must never send, is recorded.
        do_PROPFIND = do_MKCOL = do_PUT = do_GET = _handle
        do_DELETE = do_MOVE = do_COPY = do_POST = do_HEAD = _handle

    return Handler


class UploadTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.store = FakeDav()
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(cls.store))
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.all_output: list[str] = []

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()
        methods = cls.store.all_methods
        assert not methods & {"DELETE", "MOVE", "COPY"}, methods

    def setUp(self) -> None:
        self.store.reset_requests()
        self.store.truncate_puts = False
        self.store.redirect_propfind = False
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def env(self, password: str | None = FAKE_PASSWORD, host: str | None = None) -> dict:
        env = {k: v for k, v in os.environ.items() if k not in ("NC_AGENT_APP_PASSWORD",)}
        env["NEXTCLOUD_HOST"] = host or f"http://127.0.0.1:{self.port}"
        env["NEXTCLOUD_USERNAME"] = USER
        env["PYTHONIOENCODING"] = "utf-8"
        if password is not None:
            env["NC_AGENT_APP_PASSWORD"] = password
        return env

    def run_script(self, *args: str, env: dict | None = None) -> subprocess.CompletedProcess:
        result = subprocess.run(
            [sys.executable, SCRIPT, *args],
            env=env if env is not None else self.env(),
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=60,
        )
        combined = result.stdout + result.stderr
        self.all_output.append(combined)
        # AC3: the password and the Basic token never appear in any output.
        self.assertNotIn(FAKE_PASSWORD, combined)
        self.assertNotIn(FAKE_TOKEN, combined)
        self.assertNotIn("FAKE-pw", combined)
        return result

    def methods(self) -> list[str]:
        return [method for method, _ in self.store.requests]

    def make_tree(self) -> str:
        root = os.path.join(self.tmp.name, "out")
        os.makedirs(os.path.join(root, "gallery", "sub folder"))
        os.makedirs(os.path.join(root, "__pycache__"))
        with open(os.path.join(root, "Rock_1.glb"), "wb") as handle:
            handle.write(os.urandom(300_000))
        with open(os.path.join(root, "gallery", "all.png"), "wb") as handle:
            handle.write(b"\x89PNG" + os.urandom(5000))
        with open(os.path.join(root, "gallery", "sub folder", "nöte #1.txt"), "wb") as handle:
            handle.write(b"text file")
        with open(os.path.join(root, "empty.bin"), "wb"):
            pass
        with open(os.path.join(root, "__pycache__", "x.pyc"), "wb") as handle:
            handle.write(b"ignored")
        return root

    def remote(self, rel: str) -> bytes:
        return self.store.files[rel]

    # --- AC1 ---------------------------------------------------------------------

    def test_create_then_unchanged_then_differs(self) -> None:
        local = self.make_tree()
        target = "AI-Output/tests/upload-script/case1/"
        base = "AI-Output/tests/upload-script/case1"

        first = self.run_script(local, target)
        self.assertEqual(first.returncode, 0, first.stdout + first.stderr)
        self.assertEqual(first.stdout.count("created  "), 4, first.stdout)
        self.assertIn("4 created, 0 overwritten, 0 unchanged, 0 skipped, 0 FAILED", first.stdout)
        for rel in ("Rock_1.glb", "gallery/all.png", "gallery/sub folder/nöte #1.txt", "empty.bin"):
            with open(os.path.join(local, *rel.split("/")), "rb") as handle:
                data = handle.read()
            self.assertEqual(self.remote(f"{base}/{rel}"), data, rel)
        self.assertFalse(any("__pycache__" in p for p in self.store.files))
        self.assertIn("MKCOL", self.methods())

        self.store.reset_requests()
        second = self.run_script(local, target)
        self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
        self.assertEqual(second.stdout.count("unchanged  "), 4, second.stdout)
        self.assertNotIn("PUT", self.methods())

        # Same size, different content: must not count as unchanged.
        path = os.path.join(local, "gallery", "all.png")
        with open(path, "rb") as handle:
            original = handle.read()
        changed = original[:-1] + bytes([original[-1] ^ 0xFF])
        with open(path, "wb") as handle:
            handle.write(changed)

        self.store.reset_requests()
        third = self.run_script(local, target)
        self.assertEqual(third.returncode, 0, third.stdout + third.stderr)
        self.assertIn("skipped (exists, differs)  gallery/all.png", third.stdout)
        self.assertEqual(self.remote(f"{base}/gallery/all.png"), original)
        self.assertNotIn("PUT", self.methods())

        fourth = self.run_script(local, target, "--overwrite")
        self.assertEqual(fourth.returncode, 0, fourth.stdout + fourth.stderr)
        self.assertIn("overwritten  gallery/all.png", fourth.stdout)
        self.assertEqual(fourth.stdout.count("unchanged  "), 3, fourth.stdout)
        self.assertEqual(self.remote(f"{base}/gallery/all.png"), changed)

    def test_verify_failure_exits_non_zero(self) -> None:
        local = self.make_tree()
        self.store.truncate_puts = True
        result = self.run_script(local, "AI-Output/tests/upload-script/case-verify")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("FAILED", result.stdout)

    def test_redirect_is_not_followed(self) -> None:
        local = self.make_tree()
        self.store.redirect_propfind = True
        result = self.run_script(local, "AI-Output/tests/upload-script/case-redirect")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertNotIn("PUT", self.methods())
        self.assertFalse(any("elsewhere" in p for _, p in self.store.requests))

    # --- AC2 ---------------------------------------------------------------------

    def test_target_outside_ai_output_refused_without_requests(self) -> None:
        local = self.make_tree()
        bad_targets = [
            "Documents",
            "Materiavis/02_Games",
            "ai-output/x",
            "AI-OutputX/x",
            "AI-Output-x",
            "AI-Output/../Documents",
            "AI-Output/./x",
            "AI-Output//x",
            "AI-Output/x/../../Documents",
            "AI-Output/%2e%2e/Documents",
            "AI-Output/%2E%2E%2FDocuments",
            "AI-Output\\..\\Documents",
            "..\\AI-Output",
            "../AI-Output",
            "//AI-Output",
            "https://evil.example/AI-Output",
            "/remote.php/dav/files/agent/Documents",
            " AI-Output/x",
            "AI-Output/x\n",
            "",
        ]
        for target in bad_targets:
            with self.subTest(target=target):
                self.store.reset_requests()
                result = self.run_script(local, target)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn("Refused", result.stderr)
                self.assertEqual(self.store.requests, [])

    def test_plain_http_to_remote_host_refused(self) -> None:
        local = self.make_tree()
        result = self.run_script(
            local, "AI-Output/x", env=self.env(host="http://files.example.invalid")
        )
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("https", result.stderr)
        self.assertEqual(self.store.requests, [])

    # --- AC3 ---------------------------------------------------------------------

    def test_missing_password_stops_without_requests(self) -> None:
        local = self.make_tree()
        for password in (None, ""):
            with self.subTest(password=password):
                self.store.reset_requests()
                result = self.run_script(
                    local, "AI-Output/tests/upload-script/x", env=self.env(password=password)
                )
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn("NC_AGENT_APP_PASSWORD is not set", result.stderr)
                self.assertEqual(self.store.requests, [])

    def test_wrong_password_fails_and_is_not_printed(self) -> None:
        local = self.make_tree()
        result = self.run_script(
            local, "AI-Output/tests/upload-script/x", env=self.env(password="FAKE-pw-wrong")
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("FAKE-pw-wrong", result.stdout + result.stderr)

    # --- AC4 ---------------------------------------------------------------------

    def test_source_has_no_delete_and_no_credential_literal(self) -> None:
        with open(SCRIPT, encoding="utf-8") as handle:
            source = handle.read()
        for forbidden in ("DELETE", "MOVE", "COPY", "PROPPATCH"):
            self.assertNotIn(forbidden, source)
        self.assertNotIn(FAKE_PASSWORD, source)
        # The only password source is the environment variable.
        self.assertIn('PASSWORD_ENV = "NC_AGENT_APP_PASSWORD"', source)
        self.assertIsNone(re.search(r"(?i)(password|passwd|secret|token)\s*=\s*[\"'][^\"']+[\"']", source))
        self.assertIsNone(re.search(r"(?i)Basic [A-Za-z0-9+/]{8,}={0,2}", source))
        self.assertNotIn("add_argument(\"--password", source)


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=2).result
    combined = "".join(UploadTests.all_output)
    leaked = FAKE_PASSWORD in combined or FAKE_TOKEN in combined
    print(f"password in any script output: {'YES' if leaked else 'no'}")
    methods = UploadTests.store.all_methods
    print(f"methods sent to fake server over all runs: {sorted(methods)}")
    forbidden = methods & {"DELETE", "MOVE", "COPY"}
    sys.exit(0 if result.wasSuccessful() and not leaked and not forbidden else 1)
