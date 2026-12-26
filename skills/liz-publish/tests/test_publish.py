"""Tests for scripts/publish.py. No network: the post is faked, or goes to 127.0.0.1."""
import contextlib
import http.server
import io
import importlib.util
import json
import tempfile
import threading
import unittest
import urllib.parse
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "publish.py"
spec = importlib.util.spec_from_file_location("publish", SCRIPT)
publish = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publish)

TOKEN = "synthetic-token"
ANSWER = {"id": "abc", "url": "https://h/a/abc/", "expires": "2026-01-01T12:00:00Z"}


def fake_post(status=201, text=None, seen=None, groups=None):
    def post(url, kind, body, token, group=None):
        if seen is not None:
            seen.append((url, kind, token))
        if groups is not None:
            groups.append(group)
        return status, json.dumps(ANSWER) if text is None else text
    return post


class PublishTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name)
        self.page = self.dir / "page.html"
        self.page.write_text("<p>hi</p>")

    def run_main(self, args, env=None, post=None):
        env = {"PUBLISH_TOKEN": TOKEN} if env is None else env
        return publish.main(args, env, post or fake_post())

    def test_posts_a_page_to_the_default_host_with_the_token(self):
        seen = []
        self.assertEqual(self.run_main([str(self.page)], post=fake_post(seen=seen)), 0)
        self.assertEqual(seen, [("https://publish.lab.thelizardslut.fans/api/v2/artifacts/"
                                 "?title=page&tags=agent%2Cpage", "text/html", TOKEN)])

    def test_id_replaces_and_host_is_overridable(self):
        seen = []
        env = {"PUBLISH_TOKEN": TOKEN, "PUBLISH_HOST": "h.example:8443"}
        self.assertEqual(self.run_main([str(self.page), "--id", "abc"], env, fake_post(seen=seen)), 0)
        self.assertEqual(seen[0][0], "https://h.example:8443/api/v2/artifacts/abc?")

    def query(self, args):
        seen = []
        self.assertEqual(self.run_main(args, post=fake_post(seen=seen)), 0)
        return urllib.parse.parse_qs(urllib.parse.urlsplit(seen[0][0]).query)

    def test_title_defaults_to_the_title_tag_then_h1_then_the_name(self):
        self.page.write_text("<title> My &amp; page </title><h1>Other</h1>")
        self.assertEqual(self.query([str(self.page)])["title"], ["My & page"])
        self.page.write_text("<h1>Big <b>head</b></h1>")
        self.assertEqual(self.query([str(self.page)])["title"], ["Big head"])
        self.page.write_text("<p>none</p>")
        self.assertEqual(self.query([str(self.page)])["title"], ["page"])

    def test_a_bundle_takes_its_title_from_index_and_tags_it_bundle(self):
        site = self.dir / "site"
        site.mkdir()
        (site / "index.html").write_text("<title>Site</title>")
        found = self.query([str(site), "--tags", "Report, report ,Q4"])
        self.assertEqual((found["title"], found["tags"]), (["Site"], ["report,q4"]))
        self.assertEqual(self.query([str(site)])["tags"], ["agent,bundle"])

    def test_a_replacement_sends_only_the_metadata_given(self):
        self.assertEqual(self.query([str(self.page), "--id", "abc"]), {})
        self.assertEqual(self.query([str(self.page), "--id", "abc", "--title", "New"]), {"title": ["New"]})

    def test_limits_are_checked_before_posting(self):
        seen = []
        for args in (["--title", "x" * 201], ["--tags", ",".join("t%d" % n for n in range(11))],
                     ["--tags", "x" * 41], ["--summary", "x" * 501]):
            self.assertEqual(self.run_main([str(self.page), *args], post=fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_a_deprecated_notice_is_printed(self):
        answer = dict(ANSWER, deprecated={"message": "going away", "sunset": "2027-03-13"})
        with contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(self.run_main([str(self.page)], post=fake_post(text=json.dumps(answer))), 0)
        self.assertIn("going away", err.getvalue())

    def test_no_token_posts_nothing(self):
        seen = []
        self.assertEqual(self.run_main([str(self.page)], {}, fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_a_refusal_exits_1_and_never_echoes_the_token(self):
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

    def test_public_posts_over_http_in_cluster_with_the_public_token(self):
        seen = []
        env = {"PUBLISH_PUBLIC_TOKEN": "public-token", "PUBLISH_TOKEN": TOKEN}
        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = self.run_main([str(self.page), "--public", "--confirm-public"], env, fake_post(seen=seen))
        self.assertEqual(code, 0)
        self.assertEqual(seen, [("http://web-publish.web-publish-public.svc.cluster.local:8081/api/v2/artifacts/"
                                 "?title=page&tags=agent%2Cpage", "text/html", "public-token")])
        self.assertIn("without a login", err.getvalue())

    def test_public_without_confirmation_posts_nothing(self):
        seen = []
        env = {"PUBLISH_PUBLIC_TOKEN": "public-token"}
        with contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(self.run_main([str(self.page), "--public"], env, fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])
        self.assertIn("--confirm-public", err.getvalue())

    def test_public_never_sends_the_private_token(self):
        seen = []
        args = [str(self.page), "--public", "--confirm-public"]
        self.assertEqual(self.run_main(args, {"PUBLISH_TOKEN": TOKEN}, fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_confirm_public_alone_is_refused(self):
        seen = []
        self.assertEqual(self.run_main([str(self.page), "--confirm-public"], post=fake_post(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_public_host_may_be_a_port_forward_but_not_outside_the_cluster(self):
        args = [str(self.page), "--public", "--confirm-public"]
        seen = []
        env = {"PUBLISH_PUBLIC_TOKEN": "p", "PUBLISH_PUBLIC_HOST": "127.0.0.1:18081"}
        self.assertEqual(self.run_main(args, env, fake_post(seen=seen)), 0)
        self.assertTrue(seen[0][0].startswith("http://127.0.0.1:18081/api/v2/artifacts/?"))
        for host in ("evil.example", "pages-public.lab.thelizardslut.fans", "x.svc.cluster.local.evil.example"):
            seen = []
            env = {"PUBLISH_PUBLIC_TOKEN": "p", "PUBLISH_PUBLIC_HOST": host}
            self.assertEqual(self.run_main(args, env, fake_post(seen=seen)), 2, host)
            self.assertEqual(seen, [], host)

    def test_the_real_post_sends_a_bearer_header_and_does_not_follow_redirects(self):
        got = {}

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                got["auth"] = self.headers["Authorization"]
                self.send_response(302)
                self.send_header("Location", "http://elsewhere.invalid/")
                self.end_headers()

            def log_message(self, *a):
                pass

        server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        status, _ = publish.send(f"http://127.0.0.1:{server.server_port}/api/artifacts/", "text/html", b"x", TOKEN)
        self.assertEqual((status, got["auth"]), (302, f"Bearer {TOKEN}"))


def fake_call(status=200, text="{}", seen=None):
    def call(url, method, token):
        if seen is not None:
            seen.append((url, method, token))
        return status, text
    return call


class TtlListDeleteTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.page = Path(folder.name) / "page.html"
        self.page.write_text("<p>hi</p>")

    def query(self, args):
        seen = []
        code = publish.main(args, {"PUBLISH_TOKEN": TOKEN}, fake_post(seen=seen))
        return code, (urllib.parse.parse_qs(urllib.parse.urlsplit(seen[0][0]).query) if seen else None)

    def test_ttl_is_sent_on_a_new_page_and_on_a_replacement(self):
        self.assertEqual(self.query([str(self.page), "--ttl", "3600"])[1]["ttl"], ["3600"])
        self.assertEqual(self.query([str(self.page), "--ttl", "-1"])[1]["ttl"], ["-1"])
        self.assertEqual(self.query([str(self.page), "--id", "abc", "--ttl", "-1"])[1], {"ttl": ["-1"]})
        self.assertNotIn("ttl", self.query([str(self.page)])[1])

    def test_a_bad_ttl_posts_nothing(self):
        for ttl in ("0", "-2", "abc", "2592001", "1.5"):
            with contextlib.redirect_stderr(io.StringIO()) as err:
                self.assertEqual(self.query([str(self.page), "--ttl", ttl]), (2, None), ttl)
            self.assertIn("--ttl", err.getvalue())
        self.assertEqual(self.query([str(self.page), "--ttl", "2592000"])[1]["ttl"], ["2592000"])

    def test_list_gets_the_pages_with_the_token_and_prints_them(self):
        seen = []
        answer = json.dumps({"artifacts": [{"id": "abc", "kept": True}]})
        with contextlib.redirect_stdout(io.StringIO()) as out:
            code = publish.main(["--list"], {"PUBLISH_TOKEN": TOKEN}, call=fake_call(text=answer, seen=seen))
        self.assertEqual(code, 0)
        self.assertEqual(seen, [("https://publish.lab.thelizardslut.fans/api/v2/artifacts", "GET", TOKEN)])
        self.assertEqual(json.loads(out.getvalue()), {"artifacts": [{"id": "abc", "kept": True}]})

    def test_delete_sends_delete_for_that_id(self):
        seen = []
        answer = json.dumps({"id": "abc", "deleted": ["abc"]})
        with contextlib.redirect_stdout(io.StringIO()) as out:
            code = publish.main(["--delete", "abc"], {"PUBLISH_TOKEN": TOKEN}, call=fake_call(text=answer, seen=seen))
        self.assertEqual(code, 0)
        self.assertEqual(seen, [("https://publish.lab.thelizardslut.fans/api/v2/artifacts/abc", "DELETE", TOKEN)])
        self.assertEqual(json.loads(out.getvalue())["deleted"], ["abc"])

    def test_delete_on_public_uses_the_public_instance_without_a_confirmation(self):
        seen = []
        env = {"PUBLISH_PUBLIC_TOKEN": "public-token\n", "PUBLISH_TOKEN": TOKEN}
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as err:
            code = publish.main(["--delete", "abc", "--public"], env, call=fake_call(seen=seen))
        self.assertEqual(code, 0)
        self.assertEqual(seen, [("http://web-publish.web-publish-public.svc.cluster.local:8081/api/v2/artifacts/abc",
                                 "DELETE", "public-token")])
        self.assertEqual(err.getvalue(), "")

    def test_an_unknown_id_is_a_refusal_and_bad_ids_are_never_sent(self):
        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = publish.main(["--delete", "abc"], {"PUBLISH_TOKEN": TOKEN},
                                call=fake_call(404, '{"error": "no such page"}'))
        self.assertEqual(code, 1)
        self.assertIn("HTTP 404", err.getvalue())
        seen = []
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(publish.main(["--delete", "../x"], {"PUBLISH_TOKEN": TOKEN}, call=fake_call(seen=seen)), 2)
        self.assertEqual(seen, [])

    def test_list_and_delete_take_no_page_and_publishing_needs_one(self):
        for args in (["--list", str(self.page)], ["--delete", "abc", str(self.page)], ["--list", "--delete", "abc"],
                     ["--list", "--ttl", "-1"], []):
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as stop:
                publish.main(args, {"PUBLISH_TOKEN": TOKEN}, call=fake_call())
            self.assertEqual(stop.exception.code, 2, args)

    def test_the_public_warning_says_internet_not_lan(self):
        env = {"PUBLISH_PUBLIC_TOKEN": "p"}
        with contextlib.redirect_stderr(io.StringIO()) as err, contextlib.redirect_stdout(io.StringIO()):
            publish.main([str(self.page), "--public", "--confirm-public"], env, fake_post())
        self.assertIn("internet", err.getvalue())
        self.assertNotIn("LAN", err.getvalue())

    def test_the_real_call_sends_a_bearer_header_and_the_method(self):
        got = {}

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_DELETE(self):
                got["line"] = (self.command, self.path, self.headers["Authorization"])
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b'{"deleted": ["abc"]}')

            def log_message(self, *a):
                pass

        server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        status, text = publish.call(f"http://127.0.0.1:{server.server_port}/api/v2/artifacts/abc", "DELETE", TOKEN)
        self.assertEqual((status, json.loads(text)), (200, {"deleted": ["abc"]}))
        self.assertEqual(got["line"], ("DELETE", "/api/v2/artifacts/abc", f"Bearer {TOKEN}"))


class GroupTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.page = Path(folder.name) / "page.html"
        self.page.write_text("<p>hi</p>")

    def run_main(self, args, seen, groups):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as err:
            code = publish.main(args, {"PUBLISH_TOKEN": TOKEN}, fake_post(seen=seen, groups=groups))
        return code, err.getvalue()

    def test_group_sends_the_head_id_on_a_new_post(self):
        seen, groups = [], []
        self.assertEqual(self.run_main([str(self.page), "--group", "head1"], seen, groups)[0], 0)
        self.assertEqual(groups, ["head1"])
        self.assertTrue(seen[0][0].startswith("https://publish.lab.thelizardslut.fans/api/v2/artifacts/?"))
        groups = []
        self.run_main([str(self.page)], [], groups)
        self.assertEqual(groups, [None])

    def test_group_with_id_is_refused_before_posting(self):
        seen = []
        code, err = self.run_main([str(self.page), "--group", "head1", "--id", "abc"], seen, [])
        self.assertEqual((code, seen), (2, []))
        self.assertIn("first post", err)

    def test_a_bad_group_id_is_never_sent(self):
        seen = []
        self.assertEqual(self.run_main([str(self.page), "--group", "../x"], seen, [])[0], 2)
        self.assertEqual(seen, [])

    def test_list_and_delete_take_no_group(self):
        for args in (["--list", "--group", "h"], ["--delete", "abc", "--group", "h"]):
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as stop:
                publish.main(args, {"PUBLISH_TOKEN": TOKEN}, call=fake_call())
            self.assertEqual(stop.exception.code, 2, args)

    def test_help_explains_group(self):
        with contextlib.redirect_stdout(io.StringIO()) as out, self.assertRaises(SystemExit):
            publish.main(["--help"], {})
        text = " ".join(out.getvalue().split())
        self.assertIn("--group HEAD_ID", text)
        self.assertIn("subpage", text)

    def test_the_real_post_sends_the_group_header(self):
        got = {}

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                got["group"] = self.headers["X-Artifact-Group"]
                self.rfile.read(int(self.headers["Content-Length"]))
                self.send_response(201)
                self.end_headers()
                self.wfile.write(b"{}")

            def log_message(self, *a):
                pass

        server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        url = f"http://127.0.0.1:{server.server_port}/api/v2/artifacts/"
        publish.send(url, "text/html", b"x", TOKEN, "head1")
        self.assertEqual(got["group"], "head1")
        publish.send(url, "text/html", b"x", TOKEN)
        self.assertIsNone(got["group"])


if __name__ == "__main__":
    unittest.main()
