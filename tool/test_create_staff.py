import io
import unittest

import create_staff


class CreateStaffTest(unittest.TestCase):
    def test_totp_matches_rfc_6238(self):
        self.assertEqual(create_staff.totp("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", 59), "287082")

    def test_only_staging_without_the_production_flag(self):
        create_staff.check_server("https://auth-api.staging.regisse.com", production=False)
        with self.assertRaises(SystemExit):
            create_staff.check_server("https://auth-api.regisse.com", production=False)
        create_staff.check_server("https://auth-api.regisse.com", production=True)
        with self.assertRaises(SystemExit):
            create_staff.check_server("http://auth-api.staging.regisse.com", production=False)

    def test_secrets_are_never_written_to_a_pipe_or_file(self):
        with self.assertRaises(SystemExit):
            create_staff.require_terminal(io.StringIO())


if __name__ == "__main__":
    unittest.main()
