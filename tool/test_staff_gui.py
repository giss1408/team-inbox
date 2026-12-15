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
