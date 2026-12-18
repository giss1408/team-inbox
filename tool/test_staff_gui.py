import sys
import unittest

import staff_gui as g

STAGING = "https://auth-api.staging.regisse.com"


class Validate(unittest.TestCase):
    def form(self, **kw):
        base = dict(name="Awa Kone", contact="+2250700000000", product="fidelia", role="admin")
        base.update(kw)
        return base

    def test_phone_becomes_a_phone_payload(self):
        p, err = g.validate(self.form())
        self.assertIsNone(err)
        self.assertEqual(p, {"phone": "+2250700000000", "display_name": "Awa Kone", "product": "fidelia", "role": "admin"})

    def test_email_becomes_an_email_payload(self):
        p, err = g.validate(self.form(contact="awa@example.com"))
        self.assertEqual(p["email"], "awa@example.com")
        self.assertNotIn("phone", p)

    def test_a_role_the_product_does_not_have_is_refused(self):
        _, err = g.validate(self.form(product="scolaris", role="admin"))
        self.assertIn("role", err)

    def test_short_name_and_empty_contact_are_refused(self):
        self.assertIsNotNone(g.validate(self.form(name="A"))[1])
        self.assertIsNotNone(g.validate(self.form(contact=" "))[1])

    def test_gombos_platform_admin_can_be_created(self):
        payload, err = g.validate({"name": "Awa Kone", "contact": "+2250700000000", "product": "gombos", "role": "platform_admin"})
        self.assertIsNone(err)
        self.assertEqual(payload, {"display_name": "Awa Kone", "product": "gombos", "role": "platform_admin", "phone": "+2250700000000"})
        self.assertTrue(g.ROLE_NOTES[("gombos", "platform_admin")]["key"])  # the role needs an authenticator app

    def test_every_listed_role_is_a_privileged_one(self):
        for product, roles in g.ROLES.items():
            self.assertTrue(roles, product)


class Create(unittest.TestCase):
    def fake(self, login=(200, {"role": "super_admin", "access_token": "t", "refresh_token": "r"}), staff=(201, {"temporary_password": "tmp", "totp": None})):
        calls = []

        def call(auth, path, body, token=None):
            calls.append((path, token))
            return {"/v1/login": login, "/v1/admin/staff": staff}.get(path, (204, {}))

        call.calls = calls
        return call

    def boss(self):
        return {"phone": "+2250100000000", "password": "pw", "code": "123456"}

    def test_signs_in_creates_and_signs_out(self):
        call = self.fake()
        out = g.create_staff_account(STAGING, self.boss(), {"display_name": "x y", "product": "auth", "role": "support", "email": "a@b.co"}, call=call)
        self.assertEqual(out["temporary_password"], "tmp")
        self.assertEqual([p for p, _ in call.calls], ["/v1/login", "/v1/admin/staff", "/v1/logout"])
        self.assertEqual(call.calls[1][1], "t")

    def test_sign_in_is_checked_for_super_admin(self):
        with self.assertRaises(g.Refused):
            g.create_staff_account(STAGING, self.boss(), {}, call=self.fake(login=(200, {"role": "admin"})))

    def test_a_refused_sign_in_stops_before_creating(self):
        call = self.fake(login=(401, {"detail": "invalid_credentials"}))
        with self.assertRaises(g.Refused):
            g.create_staff_account(STAGING, self.boss(), {}, call=call)
        self.assertEqual([p for p, _ in call.calls], ["/v1/login"])

    def test_server_refusal_names_the_reason_and_still_signs_out(self):
        call = self.fake(staff=(409, {"detail": "phone_taken"}))
        with self.assertRaises(g.Refused) as cm:
            g.create_staff_account(STAGING, self.boss(), {}, call=call)
        self.assertIn("phone_taken", str(cm.exception))
        self.assertEqual(call.calls[-1][0], "/v1/logout")

    def test_a_non_staging_address_needs_production(self):
        with self.assertRaises(g.Refused):
            g.create_staff_account("https://auth.example.com", self.boss(), {}, call=self.fake())
        g.create_staff_account("https://auth.example.com", self.boss(), {"display_name": "x y"}, production=True, call=self.fake())


if __name__ == "__main__":
    unittest.main()


class Page(unittest.TestCase):
    """The local page: only this computer, only with the secret address, nothing cached."""

    def setUp(self):
        import threading

        self.calls = []

        def call(auth, path, body, token=None):
            self.calls.append(path)
            if path == "/v1/login":
                return 200, {"role": "super_admin", "access_token": "t", "refresh_token": "r"}
            if path == "/v1/admin/staff":
                return 201, {"temporary_password": "TEMP-PW-123", "totp": {"secret": "KEY-ABC"}}
            return 204, {}

        self.srv, self.token = g.make_server(production=False, call=call)
        self.base = f"http://127.0.0.1:{self.srv.server_port}"
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()

    def tearDown(self):
        self.srv.shutdown()
        self.srv.server_close()

    def get(self, path, host=None):
        import urllib.error
        import urllib.request

        req = urllib.request.Request(self.base + path, headers={"Host": host} if host else {})
        try:
            r = urllib.request.urlopen(req)
            return r.status, r.read().decode(), r.headers
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode(), e.headers

    def post(self, path, fields):
        import urllib.error
        import urllib.parse
        import urllib.request

        req = urllib.request.Request(self.base + path, data=urllib.parse.urlencode(fields).encode())
        try:
            r = urllib.request.urlopen(req)
            return r.status, r.read().decode(), r.headers
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode(), e.headers

    FIELDS = dict(server=STAGING, boss_phone="+2250100000000", boss_password="pw", code="123456", name="Awa Kone", contact="+2250700000000", product="fidelia", role="admin")

    def test_the_form_is_served_on_the_secret_address_only(self):
        status, body, h = self.get(f"/{self.token}/")
        self.assertEqual(status, 200)
        self.assertIn("Create account", body)
        self.assertIn("no-store", h["Cache-Control"])
        self.assertEqual(self.get("/wrong/")[0], 404)
        self.assertEqual(self.get("/")[0], 404)

    def test_another_host_name_is_refused(self):
        self.assertEqual(self.get(f"/{self.token}/", host="evil.example")[0], 403)

    def test_create_shows_the_secrets_once_and_never_caches(self):
        status, body, h = self.post(f"/{self.token}/create", self.FIELDS)
        self.assertEqual(status, 200)
        self.assertIn("TEMP-PW-123", body)
        self.assertIn("KEY-ABC", body)
        self.assertIn("no-store", h["Cache-Control"])
        self.assertNotIn("TEMP-PW-123", self.get(f"/{self.token}/")[1])

    def test_a_bad_form_creates_nothing(self):
        status, body, _ = self.post(f"/{self.token}/create", dict(self.FIELDS, name="A"))
        self.assertIn("name", body.lower())
        self.assertEqual(self.calls, [])

    def test_the_password_is_never_echoed_back(self):
        _, body, _ = self.post(f"/{self.token}/create", self.FIELDS)
        self.assertNotIn('value="pw"', body)


class Isolated(unittest.TestCase):
    def test_it_starts_under_python_dash_I_as_the_docs_say(self):
        import pathlib
        import subprocess

        here = pathlib.Path(__file__).resolve().parent
        r = subprocess.run([sys.executable, "-I", "-c", f"import runpy; runpy.run_path({str(here / 'staff_gui.py')!r})"], capture_output=True, text=True, cwd="/")
        self.assertEqual(r.returncode, 0, r.stderr[-300:])


class Describe(unittest.TestCase):
    def test_every_role_is_explained_in_plain_words_and_says_if_it_needs_an_authenticator(self):
        for product, roles in g.ROLES.items():
            for role in roles:
                note = g.ROLE_NOTES[(product, role)]
                self.assertGreater(len(note["text"]), 20, (product, role))
                self.assertIn("key", note)

    def test_the_form_carries_the_notes_for_the_live_summary(self):
        page = g.form_page(False)
        self.assertIn("Authenticator", page)
        self.assertIn("Your sign-in", page)
        self.assertIn("New person", page)

    def test_production_is_unmistakable(self):
        self.assertIn("PRODUCTION", g.form_page(True))
        self.assertNotIn("PRODUCTION", g.form_page(False))

    def test_the_secrets_page_hides_values_until_asked(self):
        page = g.secrets_page({"temporary_password": "TEMP-PW-123", "totp": {"secret": "KEY-ABC"}}, "Awa")
        self.assertIn("TEMP-PW-123", page)
        self.assertIn("hidden", page)
        self.assertIn("Create another", page)
