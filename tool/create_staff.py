#!/usr/bin/env python3
"""Creates a back-office account (`support` for the phone, or a second `super_admin`) on the sign-in service.

    python3 -I create_staff.py <admin.json> <email> <name> <support|super_admin> [--auth URL] [--production]

admin.json: {"phone": "...", "password": "...", "totp_secret": "..."} of a super admin. Delete it afterwards.
The temporary password and authenticator key are shown once, on the terminal only: run this yourself.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import struct
import sys
import time
import urllib.error
import urllib.request

STAGING = "https://auth-api.staging.regisse.com"


def totp(secret: str, at: float) -> str:
    """RFC 6238: SHA-1, 30 s, 6 digits."""
    s = secret.replace(" ", "").upper()
    key = base64.b32decode(s + "=" * (-len(s) % 8))
    mac = hmac.new(key, struct.pack(">Q", int(at) // 30), hashlib.sha1).digest()
    offset = mac[-1] & 15
    return f"{(struct.unpack('>I', mac[offset:offset + 4])[0] & 0x7FFFFFFF) % 10**6:06d}"


def check_server(url: str, *, production: bool) -> None:
    if not url.startswith("https://"):
        raise SystemExit("the server address must be https")
    if ".staging." not in url and not production:
        raise SystemExit("not a staging address: add --production if that is what you mean")


def require_terminal(stream) -> None:
    if not stream.isatty():
        raise SystemExit("run this in a terminal yourself: the output holds a password and a key")


def call(auth: str, path: str, body: dict, token: str | None = None) -> tuple[int, dict]:
    headers = {"Content-Type": "application/json", "User-Agent": "team-inbox-tool"}
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(auth + path, data=json.dumps(body).encode(), headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("admin_file")
    p.add_argument("email")
    p.add_argument("name")
    p.add_argument("role", choices=["support", "super_admin"])
    p.add_argument("--auth", default=STAGING)
    p.add_argument("--production", action="store_true")
    a = p.parse_args()
    check_server(a.auth, production=a.production)
    require_terminal(sys.stdout)

    with open(a.admin_file) as f:
        boss = json.load(f)
    status, session = call(a.auth, "/v1/login", {"phone": boss["phone"], "password": boss["password"], "product": "auth", "app": "admin",
                                                 "totp": totp(boss["totp_secret"], time.time())})
    if status != 200 or session.get("role") != "super_admin":
        raise SystemExit(f"super admin sign-in refused: {status} {session.get('detail') or session.get('role')}")
    status, out = call(a.auth, "/v1/admin/staff", {"email": a.email, "display_name": a.name, "product": "auth", "role": a.role}, session["access_token"])
    call(a.auth, "/v1/logout", {"refresh_token": session["refresh_token"]})
    if status != 201:
        raise SystemExit(f"refused: {status} {out.get('detail')}")
    print(f"\n{a.role} account created for {a.email}. Shown once: note it now.\n")
    print(f"  temporary password (72 h): {out['temporary_password']}")
    if out.get("totp"):
        print(f"  authenticator key:         {out['totp']['secret']}")
        print(f"  or this address:           {out['totp']['uri']}")


if __name__ == "__main__":
    main()
