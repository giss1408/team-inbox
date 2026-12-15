#!/usr/bin/env python3
"""A page, served only on this computer, to create a back-office account on the sign-in service. Run it yourself:

    python3 -I staff_gui.py [--production]

It opens in your browser at a secret address on 127.0.0.1 (nothing leaves your computer except the call to the sign-in
service). You type your super admin phone, password and the CURRENT 6-digit authenticator code. Nothing is written to disk
and no admin.json is needed. The new person's temporary password and authenticator key are shown once, on the page that
answers, and are not kept. Only a super admin can create staff; the server enforces it.
"""
from __future__ import annotations

import html
import os
import secrets
import sys
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # `python3 -I` leaves this folder out of the path
from create_staff import STAGING, call as http_call  # noqa: E402

# Roles a super admin may create, per product (the server holds the real list and refuses anything else).
ROLES = {
    "auth": ["support", "admin", "super_admin"],
    "fidelia": ["admin", "agent", "super_admin"],
    "scolaris": ["platform_admin"],
    "eventafrik": ["platform_admin"],
    "supermarket": ["platform_admin"],
    "flariane": ["operator", "viewer", "pickup", "super_admin"],
}


class Refused(Exception):
    """A reason to show the person, never a secret."""


def validate(form: dict) -> tuple[dict, str | None]:
    name, contact = form["name"].strip(), form["contact"].strip()
    if len(name) < 2:
        return {}, "Enter the person's name."
    if not contact:
        return {}, "Enter a phone number (+225...) or an email."
    if form["role"] not in ROLES.get(form["product"], []):
        return {}, f"The role {form['role']} does not exist in {form['product']}."
    payload = {"display_name": name, "product": form["product"], "role": form["role"]}
    payload["email" if "@" in contact else "phone"] = contact
    return payload, None


def create_staff_account(auth: str, boss: dict, payload: dict, *, production: bool = False, call=http_call) -> dict:
    if not auth.startswith("https://"):
        raise Refused("The server address must be https.")
    if ".staging." not in auth and not production:
        raise Refused("That is not a staging address. Start the tool with --production if you mean it.")
    status, session = call(auth, "/v1/login", {"phone": boss["phone"], "password": boss["password"], "product": "auth", "app": "admin", "totp": boss["code"]})
    if status != 200 or session.get("role") != "super_admin":
        raise Refused("Sign-in refused: " + str(session.get("detail") or "this account is not a super admin") + f" ({status})")
    try:
        status, out = call(auth, "/v1/admin/staff", payload, session["access_token"])
    finally:
        call(auth, "/v1/logout", {"refresh_token": session.get("refresh_token", "")})
    if status != 201:
        raise Refused(f"Refused by the server: {out.get('detail')} ({status})")
    return out


STYLE = "body{font:16px system-ui;max-width:34rem;margin:2rem auto;padding:0 1rem}label{display:block;margin:.7rem 0 .2rem}input,select{width:100%;padding:.5rem;font:inherit}button{margin-top:1rem;padding:.6rem 1.2rem;font:inherit}.err{color:#a00}.secret{font:1.1rem ui-monospace,monospace;background:#f3f3f3;padding:.6rem;word-break:break-all}"
FIELDS = [("server", "Server", "text"), ("boss_phone", "Your phone (super admin)", "text"), ("boss_password", "Your password", "password"),
          ("code", "Authenticator code now (6 digits)", "text"), ("name", "New person's name", "text"), ("contact", "Their phone (+225...) or email", "text")]


def form_page(production: bool, message: str = "", keep: dict | None = None) -> str:
    keep = keep or {}
    rows = ""
    for key, label, kind in FIELDS:
        value = "" if kind == "password" or key == "code" else keep.get(key, STAGING if key == "server" else "")
        rows += f'<label>{label}</label><input name="{key}" type="{kind}" value="{html.escape(value, quote=True)}" autocomplete="off">'
    products = "".join(f'<option{" selected" if p == keep.get("product", "fidelia") else ""}>{p}</option>' for p in ROLES)
    return (f"<!doctype html><meta charset=utf-8><title>Create staff account</title><style>{STYLE}</style>"
            f"<h1>Create staff account{' - PRODUCTION' if production else ' - staging'}</h1><p class=err>{html.escape(message)}</p>"
            f'<form method=post action=create>{rows}<label>Product</label><select name=product id=product>{products}</select>'
            f'<label>Role</label><select name=role id=role></select><button>Create account</button></form>'
            f"<script>const R={json_roles()};const p=document.getElementById('product'),r=document.getElementById('role');"
            f"function fill(){{r.innerHTML=R[p.value].map(x=>'<option>'+x+'</option>').join('')}}p.onchange=fill;fill();</script>")


def json_roles() -> str:
    import json

    return json.dumps(ROLES)


def secrets_page(out: dict, who: str) -> str:
    items = f'<p>Temporary password (valid 72 hours)</p><div class=secret>{html.escape(out["temporary_password"])}</div>'
    if out.get("totp"):
        items += f'<p>Authenticator key</p><div class=secret>{html.escape(out["totp"]["secret"])}</div>'
    return (f"<!doctype html><meta charset=utf-8><title>Shown once</title><style>{STYLE}</style><h1>Account created</h1>"
            f"<p>For {html.escape(who)}. Hand these over in person. They are not kept: leaving this page loses them.</p>{items}"
            '<p><a href=".">Create another</a></p>')


def make_server(production: bool, call=http_call) -> tuple[HTTPServer, str]:
    token = secrets.token_urlsafe(24)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *a):  # the address holds the secret: keep it out of any log
            pass

        def send(self, status: int, body: str) -> None:
            data = body.encode()
            self.send_response(status)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; form-action 'self'")
            self.end_headers()
            self.wfile.write(data)

        def allowed(self) -> bool:
            # A page on another site (or a rebinding trick) cannot reach this: only our own host name, only the secret path.
            host = self.headers.get("Host", "")
            if host not in (f"127.0.0.1:{self.server.server_port}", f"localhost:{self.server.server_port}"):
                self.send(403, "Forbidden")
                return False
            if not self.path.startswith(f"/{token}/"):
                self.send(404, "Not found")
                return False
            return True

        def do_GET(self):
            if self.allowed() and self.path == f"/{token}/":
                self.send(200, form_page(production))
            elif self.path.startswith(f"/{token}/"):
                self.send(404, "Not found")

        def do_POST(self):
            if not self.allowed() or self.path != f"/{token}/create":
                return
            raw = self.rfile.read(min(int(self.headers.get("Content-Length", 0)), 8192)).decode()
            f = {k: v[0] for k, v in urllib.parse.parse_qs(raw, keep_blank_values=True).items()}
            for k in ("server", "boss_phone", "boss_password", "code", "name", "contact", "product", "role"):
                f.setdefault(k, "")
            payload, err = validate(f)
            if err:
                return self.send(200, form_page(production, err, f))
            boss = {"phone": f["boss_phone"].strip(), "password": f["boss_password"], "code": f["code"].strip()}
            try:
                out = create_staff_account(f["server"].strip(), boss, payload, production=production, call=call)
            except Refused as e:
                return self.send(200, form_page(production, str(e), f))
            except Exception:  # never show an exception: it may carry an address
                return self.send(200, form_page(production, "The server did not answer. Nothing was created.", f))
            self.send(200, secrets_page(out, f["contact"].strip()))

    return HTTPServer(("127.0.0.1", 0), Handler), token


def run(production: bool) -> None:
    server, token = make_server(production)
    url = f"http://127.0.0.1:{server.server_port}/{token}/"
    print("Open this address in your browser (it opened by itself if it could). Ctrl-C to stop:\n  " + url)
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    run("--production" in sys.argv[1:])
