"""Tests for scripts/publish.py. No network and no az: both are faked."""
import importlib.util
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "publish.py"
spec = importlib.util.spec_from_file_location("publish", SCRIPT)
publish = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publish)

TOKEN = "synthetic-token"
CLIENT = "11111111-2222-3333-4444-555555555555"
ANSWER = {"id": "abc", "url": "https://h/a/abc/", "expires": "2026-01-01T12:00:00Z"}


def fake_az(code=0, out=TOKEN, calls=None):
    def run(arguments):
        if calls is not None:
            calls.append(arguments)
        return code, out, "" if code == 0 else "not signed in"
    return run


def fake_post(status=201, text=None, seen=None):
    def post(url, kind, body, token):
        if seen is not None:
            seen.append((url, kind, token))
        return status, json.dumps(ANSWER) if text is None else text
    return post


class PublishTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name)
        self.page = self.dir / "page.html"
        self.page.write_text("<p>hi</p>")
        self.env = {publish.CLIENT_ID_VARIABLE: CLIENT}

    def run_main(self, args, env=None, run=None, post=None):
        return publish.main(args, self.env if env is None else env, run or fake_az(), post or fake_post())

    def test_posts_with_the_az_token_to_the_default_host_and_the_scope_uses_the_client_id(self):
        seen, calls = [], []
        self.assertEqual(self.run_main([str(self.page)], run=fake_az(calls=calls), post=fake_post(seen=seen)), 0)
        self.assertEqual(seen, [(f"https://{publish.DEFAULT_HOST}/api/artifacts/", "text/html", TOKEN)])
        self.assertIn(f"api://{CLIENT}/post", calls[0])

    def test_id_replaces_and_host_is_overridable(self):
        seen = []
        env = {**self.env, publish.HOST_VARIABLE: "h.example:8443"}
        self.assertEqual(self.run_main([str(self.page), "--id", "abc"], env, post=fake_post(seen=seen)), 0)
        self.assertEqual(seen[0][0], "https://h.example:8443/api/artifacts/abc")

    def test_a_url_as_host_is_refused_before_any_post(self):
        seen = []
        env = {**self.env, publish.HOST_VARIABLE: "https://h.example"}
        self.assertEqual(self.run_main([str(self.page)], env, post=fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_no_sign_in_posts_nothing(self):
        seen = []
        self.assertEqual(self.run_main([str(self.page)], run=fake_az(code=1, out=""), post=fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_a_refusal_exits_1(self):
        post = fake_post(401, json.dumps({"error": f"bad {TOKEN}"}))
        self.assertEqual(self.run_main([str(self.page)], post=post), 1)

    def test_a_folder_is_zipped_without_hidden_files(self):
        site = self.dir / "site"
        (site / ".git").mkdir(parents=True)
        (site / "index.html").write_text("x")
        (site / ".secret").write_text("no")
        kind, body = publish.load(site)
        self.assertEqual(kind, "application/zip")
        self.assertEqual(zipfile.ZipFile(io.BytesIO(body)).namelist(), ["index.html"])

    def test_a_bundle_without_index_is_refused(self):
        bundle = self.dir / "b.zip"
        with zipfile.ZipFile(bundle, "w") as z:
            z.writestr("other.html", "x")
        with self.assertRaises(publish.Problem):
            publish.load(bundle)


if __name__ == "__main__":
    unittest.main()
