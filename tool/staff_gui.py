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
    "gombos": ["platform_admin"],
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


def _note(text: str, key: bool) -> dict:
    return {"text": text, "key": key}


# What each role means, in the words the person creating the account needs. `key`: the role must use an authenticator app.
ROLE_NOTES = {
    ("auth", "support"): _note("Sends WhatsApp codes and finds people from the team inbox phone. Cannot grant roles or touch staff.", True),
    ("auth", "admin"): _note("Runs the WhatsApp queue, switches accounts on and off and manages ordinary roles for every product.", True),
    ("auth", "super_admin"): _note("Full control of sign-in: creates and resets staff. Keep to two people.", True),
    ("fidelia", "admin"): _note("Runs Fidelia: enrols merchants and agents and sees the whole platform.", True),
    ("fidelia", "agent"): _note("Field agent who helps merchants. Signs in to the agent app.", False),
    ("fidelia", "super_admin"): _note("Highest Fidelia role, with the sign-in super admin's reach in this product.", True),
    ("gombos", "platform_admin"): _note("Runs the Gombos back office: sign-up approvals, identity and address checks, offer moderation and staff devices.", True),
    ("scolaris", "platform_admin"): _note("Runs Scolaris: schools, the WhatsApp relay and the first director of each school.", True),
    ("eventafrik", "platform_admin"): _note("Runs eventAfrik: the WhatsApp relay and vendor checks.", True),
    ("supermarket", "platform_admin"): _note("Runs Supermarket: retailers, their staff and the WhatsApp relay.", True),
    ("flariane", "operator"): _note("Runs day-to-day Flariane operations.", True),
    ("flariane", "viewer"): _note("Can look at Flariane, not change anything.", True),
    ("flariane", "pickup"): _note("Hands parcels over at a pickup point.", True),
    ("flariane", "super_admin"): _note("Highest Flariane role.", True),
}

STYLE = """
:root{--chalk:#F6F7F9;--paper:#fff;--ink:#16213A;--slate:#5B6578;--line:#DCE0E8;--cobalt:#2F54EB;--cobalt-d:#2443C2;--bad:#B3261E;--bad-bg:#FDECEA;--ok:#1F7A53;
--serif:"Iowan Old Style","Palatino Linotype",Charter,Georgia,serif;--sans:system-ui,-apple-system,"Segoe UI",sans-serif;--mono:ui-monospace,"SF Mono",Menlo,monospace}
*{box-sizing:border-box}body{margin:0;background:var(--chalk);color:var(--ink);font:16px/1.5 var(--sans)}
.band{background:var(--bad);color:#fff;text-align:center;padding:.45rem;font-weight:600}
header,main{max-width:62rem;margin:0 auto;padding:0 1.25rem}header{padding-top:2rem}
h1{font:600 2rem/1.15 var(--serif);margin:0 0 .25rem}.sub{color:var(--slate);margin:0 0 1.5rem;max-width:36rem}
.env{display:inline-block;font-size:.85rem;border:1px solid var(--line);background:var(--paper);border-radius:99px;padding:.1rem .7rem;color:var(--slate);margin-bottom:.8rem}
.env.prod{border-color:var(--bad);color:var(--bad);font-weight:600}
.grid{display:grid;grid-template-columns:minmax(0,1fr) 19rem;gap:2rem;align-items:start;padding-bottom:4rem}
@media(max-width:860px){.grid{grid-template-columns:1fr}}
fieldset{border:1px solid var(--line);background:var(--paper);border-radius:10px;padding:1rem 1.25rem 1.25rem;margin:0 0 1.25rem}
legend{font:600 1.15rem var(--serif);padding:0 .4rem}
label{display:block;font-weight:600;margin:.9rem 0 .25rem}.hint{color:var(--slate);font-weight:400;font-size:.9rem}
input[type=text],input[type=password],select{width:100%;padding:.65rem .75rem;font:inherit;border:1px solid #B9C0CD;border-radius:7px;background:#fff;color:var(--ink)}
input:focus-visible,select:focus-visible,button:focus-visible,.role:focus-within{outline:3px solid #9DB2FF;outline-offset:2px}
.pw{position:relative}.pw button{position:absolute;right:.35rem;top:.3rem;margin:0;padding:.3rem .6rem;background:transparent;color:var(--cobalt);border:0;font-size:.9rem}
.code{letter-spacing:.35em;font:1.3rem var(--mono)!important;max-width:11rem}
.roles{display:grid;gap:.6rem;margin-top:.4rem}
.role{display:block;border:1px solid var(--line);border-radius:8px;padding:.7rem .9rem;cursor:pointer;font-weight:400;margin:0}
.role b{display:block}.role span{color:var(--slate);font-size:.92rem}.role input{position:absolute;opacity:0}
.role:has(input:checked){border-color:var(--cobalt);background:#F1F4FF;box-shadow:inset 3px 0 0 var(--cobalt)}
button.go{width:100%;margin-top:.5rem;padding:.85rem 1rem;font:600 1.05rem var(--sans);background:var(--cobalt);color:#fff;border:0;border-radius:8px;cursor:pointer}
button.go:hover{background:var(--cobalt-d)}button.go:disabled{opacity:.6;cursor:wait}
.err{background:var(--bad-bg);color:var(--bad);border-left:4px solid var(--bad);padding:.7rem 1rem;border-radius:6px;margin:0 0 1.25rem;font-weight:600}
aside{position:sticky;top:1.5rem;background:var(--ink);color:#EEF1F8;border-radius:12px;padding:1.4rem}
aside h2{font:600 1.15rem var(--serif);margin:0 0 .8rem;color:#fff}aside .who{font:600 1.4rem/1.2 var(--serif);word-break:break-word}
aside .where{color:#AAB4CC;margin:.15rem 0 1rem}aside p{margin:.5rem 0;color:#D5DBEA;font-size:.95rem}
aside ul{margin:.8rem 0 0;padding:0;list-style:none}aside li{padding:.45rem 0;border-top:1px solid #2C3A5C;font-size:.93rem}
.slip{background:var(--paper);border:1px solid var(--line);border-radius:12px;padding:1.5rem;margin:0 0 1.25rem}
.slip h2{font:600 1.1rem var(--serif);margin:0 0 .3rem}.slip .label{color:var(--slate);font-size:.92rem;margin:1.1rem 0 .25rem}
.secret{font:600 1.55rem/1.35 var(--mono);word-break:break-all;transition:filter .25s;color:var(--ink)}.secret i{font-style:normal;color:var(--cobalt)}
.secret g{display:inline-block;margin-right:.7rem}.hidden .secret{filter:blur(9px);user-select:none}
.reveal{margin-top:1rem;padding:.55rem 1rem;font:600 1rem var(--sans);background:#fff;color:var(--cobalt);border:1px solid var(--cobalt);border-radius:8px;cursor:pointer}
.once{background:#FFF7E0;border-left:4px solid #C98A00;padding:.7rem 1rem;border-radius:6px;margin:0 0 1.25rem}
ol.tell{padding-left:1.2rem}ol.tell li{margin:.4rem 0}a.again{display:inline-block;margin-top:.5rem;color:var(--cobalt);font-weight:600}
@media(prefers-reduced-motion:reduce){*{transition:none!important}}
"""

JS_FORM = r"""
const R=__ROLES__,N=__NOTES__,P=document.getElementById('product'),box=document.getElementById('roles');
const nm=document.getElementById('name'),ct=document.getElementById('contact');
const out={who:document.getElementById('s-who'),where:document.getElementById('s-where'),text:document.getElementById('s-text'),key:document.getElementById('s-key')};
const want=box.dataset.want;
function roles(){const prod=P.value;box.innerHTML='';R[prod].forEach((r,i)=>{const n=N[prod+'/'+r];const l=document.createElement('label');l.className='role';
l.innerHTML='<input type="radio" name="role" value="'+r+'"'+((r===want||(!R[prod].includes(want)&&i===0))?' checked':'')+'><b>'+r.replace('_',' ')+'</b><span></span>';
l.querySelector('span').textContent=n.text;box.appendChild(l)});sum()}
function sum(){const r=box.querySelector('input:checked');const prod=P.value,role=r?r.value:'';const n=N[prod+'/'+role]||{text:'',key:false};
out.who.textContent=nm.value.trim()||'The new person';out.where.textContent=(ct.value.trim()?ct.value.trim()+' - ':'')+prod+' / '+role.replace('_',' ');
out.text.textContent=n.text;out.key.textContent=n.key?'Needs an authenticator app: you will see a key to hand over.':'Password only: no authenticator key.'}
P.onchange=roles;nm.oninput=ct.oninput=sum;box.onchange=sum;roles();
document.getElementById('showpw').onclick=function(e){e.preventDefault();const f=document.getElementById('boss_password');const t=f.type==='password';f.type=t?'text':'password';this.textContent=t?'Hide':'Show'};
document.getElementById('f').onsubmit=function(){const b=document.getElementById('go');b.disabled=true;b.textContent='Creating...'};
"""

JS_SLIP = r"""
const slip=document.getElementById('slip'),btn=document.getElementById('reveal');let t;
document.querySelectorAll('.secret').forEach(e=>{const v=e.dataset.v;e.innerHTML=v.replace(/(.{1,4})/g,m=>'<g>'+m.replace(/[0-9]/g,d=>'<i>'+d+'</i>')+'</g>')});
function hide(){slip.classList.add('hidden');btn.textContent='Show the values'}
btn.onclick=function(){if(slip.classList.contains('hidden')){slip.classList.remove('hidden');btn.textContent='Hide again';clearTimeout(t);t=setTimeout(hide,30000)}else hide()};
"""


def form_page(production: bool, message: str = "", keep: dict | None = None) -> str:
    import json

    keep = keep or {}

    def field(key: str, label: str, kind: str = "text", hint: str = "", extra: str = "") -> str:
        value = "" if kind == "password" or key == "code" else keep.get(key, STAGING if key == "server" else "")
        hint_html = f' <span class="hint">{hint}</span>' if hint else ""
        return (f'<label for="{key}">{label}{hint_html}</label>'
                f'<input id="{key}" name="{key}" type="{kind}" value="{html.escape(value, quote=True)}" autocomplete="off" {extra}>')

    products = "".join(f'<option{" selected" if p == keep.get("product", "fidelia") else ""}>{p}</option>' for p in ROLES)
    notes = {f"{p}/{r}": v for (p, r), v in ROLE_NOTES.items()}
    js = JS_FORM.replace("__ROLES__", json.dumps(ROLES)).replace("__NOTES__", json.dumps(notes)).replace("</", "<\\/")
    env = '<span class="env prod">PRODUCTION: real accounts</span>' if production else '<span class="env">Staging: test data</span>'
    band = '<div class="band">PRODUCTION: you are creating real accounts</div>' if production else ""
    error = f'<p class="err" role="alert">{html.escape(message)}</p>' if message else ""
    return (f'<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>Create staff account</title><style>{STYLE}</style>{band}"
            f'<header>{env}<h1>Create a staff account</h1><p class="sub">Only a super admin can do this. The new person\'s password and key '
            f"appear once, on the next page, to hand over in person.</p></header>"
            f'<main><div class="grid"><form id="f" method="post" action="create">{error}'
            f"<fieldset><legend>Your sign-in</legend>{field('server', 'Server')}"
            f"{field('boss_phone', 'Your phone', hint='super admin')}"
            f'<div class="pw">{field("boss_password", "Your password", "password")}<button id="showpw" type="button">Show</button></div>'
            f"{field('code', 'Authenticator code', hint='the 6 digits showing now', extra='inputmode=numeric maxlength=6 class=code')}</fieldset>"
            f"<fieldset><legend>New person</legend>{field('name', 'Name')}"
            f"{field('contact', 'Phone or email', hint='+225... or name@example.com')}"
            f'<label for="product">Product</label><select id="product" name="product">{products}</select>'
            f'<label>Role</label><div class="roles" id="roles" data-want="{html.escape(keep.get("role", ""), quote=True)}"></div></fieldset>'
            f'<button class="go" id="go">Create account</button></form>'
            f'<aside><h2>You are about to create</h2><div class="who" id="s-who"></div><div class="where" id="s-where"></div>'
            f'<p id="s-text"></p><ul><li id="s-key"></li><li>Temporary password, valid for 72 hours.</li>'
            f"<li>They must choose their own password at first sign-in.</li><li>You hand everything over in person.</li></ul></aside>"
            f"</div></main><script>{js}</script>")


def secrets_page(out: dict, who: str) -> str:
    def block(label: str, value: str) -> str:
        return f'<p class="label">{label}</p><div class="secret" data-v="{html.escape(value, quote=True)}">{html.escape(value)}</div>'

    items = block("Temporary password, valid for 72 hours", out["temporary_password"])
    steps = ["Sign in with their phone or email and this password.", "Choose a new password when asked."]
    if out.get("totp"):
        items += block("Authenticator key", out["totp"]["secret"])
        steps.append("Add the key to their authenticator app, then use the 6-digit code at sign-in.")
    tell = "".join(f"<li>{s}</li>" for s in steps)
    return (f'<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>Handover</title><style>{STYLE}</style><header><h1>Account created</h1>"
            f'<p class="sub">For {html.escape(who)}.</p></header><main>'
            f'<p class="once"><b>Shown once.</b> Leaving or reloading this page loses these values. Nothing is kept on this computer.</p>'
            f'<section class="slip hidden" id="slip"><h2>Handover slip</h2>{items}'
            f'<button class="reveal" id="reveal" type="button">Show the values</button></section>'
            f'<h2 style="font:600 1.15rem var(--serif)">Tell them</h2><ol class="tell">{tell}</ol>'
            f'<a class="again" href=".">Create another</a></main><script>{JS_SLIP}</script>')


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
