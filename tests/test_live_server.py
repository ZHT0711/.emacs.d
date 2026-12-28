import importlib.util
import os
import pathlib
import socket
import tempfile
import threading
import unittest


REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
LIVE_SERVER_PATH = REPO_ROOT / "user-lisp" / "package" / "live-server" / "live-server.py"


def load_live_server_module():
    spec = importlib.util.spec_from_file_location("live_server", LIVE_SERVER_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


LIVE_SERVER = load_live_server_module()


class LiveServerSecurityTest(unittest.TestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        self.base = pathlib.Path(self.tmpdir.name)
        self.secret_text = "TOP_SECRET_OUTSIDE_ROOT_VALUE"
        self.secret_file = self.base / "secret.txt"
        self.secret_file.write_text(self.secret_text, encoding="utf-8")

        self.web_root = self.base / "root"
        self.web_root.mkdir()
        (self.web_root / "hello.txt").write_text("hello world", encoding="utf-8")
        (self.web_root / "index.html").write_text(
            "<!doctype html><html><body>hi</body></html>", encoding="utf-8"
        )

        self.server = LIVE_SERVER.Server(("127.0.0.1", 0), LIVE_SERVER.Handler)
        self.server.state = LIVE_SERVER.State(str(self.web_root))
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)
        self.tmpdir.cleanup()

    def raw_get(self, path):
        request = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: 127.0.0.1:{self.port}\r\n"
            "Connection: close\r\n\r\n"
        ).encode("ascii")
        chunks = []
        with socket.create_connection(("127.0.0.1", self.port), timeout=5) as sock:
            sock.sendall(request)
            while True:
                chunk = sock.recv(4096)
                if not chunk:
                    break
                chunks.append(chunk)
        return b"".join(chunks).decode("utf-8", errors="replace")

    def test_percent_encoded_traversal_rejected_without_leak(self):
        response = self.raw_get("/%2e%2e/secret.txt")
        self.assertTrue(response.startswith("HTTP/1.0 403 ") or response.startswith("HTTP/1.1 403 "))
        self.assertNotIn("200 OK", response)
        self.assertNotIn(self.secret_text, response)

    def test_parent_directory_listing_rejected_without_leak(self):
        response = self.raw_get("/%2e%2e/")
        self.assertTrue(response.startswith("HTTP/1.0 403 ") or response.startswith("HTTP/1.1 403 "))
        self.assertNotIn("200 OK", response)
        self.assertNotIn("Index of", response)
        self.assertNotIn("secret.txt", response)

    def test_escaping_symlink_rejected_without_leak(self):
        escape_link = self.web_root / "escape.txt"
        try:
            os.symlink(self.secret_file, escape_link)
        except OSError as exc:
            self.skipTest(f"symlinks unavailable in this environment: {exc}")

        response = self.raw_get("/escape.txt")
        self.assertTrue(response.startswith("HTTP/1.0 403 ") or response.startswith("HTTP/1.1 403 "))
        self.assertNotIn("200 OK", response)
        self.assertNotIn(self.secret_text, response)

    def test_valid_file_and_root_directory_served(self):
        file_response = self.raw_get("/hello.txt")
        self.assertTrue(
            file_response.startswith("HTTP/1.0 200 ") or file_response.startswith("HTTP/1.1 200 ")
        )
        self.assertIn("hello world", file_response)

        root_response = self.raw_get("/")
        self.assertTrue(
            root_response.startswith("HTTP/1.0 200 ") or root_response.startswith("HTTP/1.1 200 ")
        )
        self.assertIn("Index of /", root_response)
        self.assertIn("hello.txt", root_response)

        html_response = self.raw_get("/index.html")
        self.assertTrue(
            html_response.startswith("HTTP/1.0 200 ") or html_response.startswith("HTTP/1.1 200 ")
        )
        self.assertIn("hi", html_response)
        self.assertIn("/__live_reload", html_response)


if __name__ == "__main__":
    unittest.main()
