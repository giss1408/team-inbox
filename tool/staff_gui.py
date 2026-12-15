#!/usr/bin/env python3
"""A small window to create a back-office account on the sign-in service. Run it yourself, on your own computer:

    python3 -I staff_gui.py [--production]

You type your super admin phone, password and the CURRENT 6-digit authenticator code. Nothing is written to disk and no
admin.json is needed. The new person's temporary password and authenticator key are shown once, in a window, and wiped
when you close it. Only a super admin can create staff; the server enforces it.
"""
from __future__ import annotations

import sys

from create_staff import STAGING, call as http_call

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


def run(production: bool) -> None:
    import tkinter as tk
    from tkinter import ttk

    root = tk.Tk()
    root.title("Create staff account" + (" - PRODUCTION" if production else " - staging"))
    root.resizable(False, False)
    f = ttk.Frame(root, padding=14)
    f.grid()
    v = {k: tk.StringVar() for k in ("server", "boss_phone", "boss_password", "code", "name", "contact", "product", "role")}
    v["server"].set(STAGING)
    v["product"].set("fidelia")
    v["role"].set("admin")
    status = tk.StringVar()

    rows = [("Server", "server", None), ("Your phone (super admin)", "boss_phone", None), ("Your password", "boss_password", "*"),
            ("Authenticator code now", "code", None), ("New person's name", "name", None), ("Phone (+225...) or email", "contact", None)]
    for i, (label, key, mask) in enumerate(rows):
        ttk.Label(f, text=label).grid(row=i, column=0, sticky="w", pady=2)
        ttk.Entry(f, textvariable=v[key], width=38, show=mask or "").grid(row=i, column=1, pady=2)
    n = len(rows)
    ttk.Label(f, text="Product").grid(row=n, column=0, sticky="w", pady=2)
    prod = ttk.Combobox(f, textvariable=v["product"], values=list(ROLES), state="readonly", width=35)
    prod.grid(row=n, column=1, pady=2)
    ttk.Label(f, text="Role").grid(row=n + 1, column=0, sticky="w", pady=2)
    role = ttk.Combobox(f, textvariable=v["role"], values=ROLES["fidelia"], state="readonly", width=35)
    role.grid(row=n + 1, column=1, pady=2)

    def product_changed(_=None):
        role["values"] = ROLES[v["product"].get()]
        v["role"].set(ROLES[v["product"].get()][0])

    prod.bind("<<ComboboxSelected>>", product_changed)

    def show_secrets(out: dict, who: str) -> None:
        w = tk.Toplevel(root)
        w.title("Shown once")
        ttk.Label(w, text=f"Account created for {who}.\nHand these over in person, then close this window.", padding=10).grid(columnspan=2)
        items = [("Temporary password (72 h)", out["temporary_password"])]
        if out.get("totp"):
            items.append(("Authenticator key", out["totp"]["secret"]))
        for i, (label, value) in enumerate(items, start=1):
            ttk.Label(w, text=label, padding=(10, 4)).grid(row=i, column=0, sticky="w")
            e = ttk.Entry(w, width=40)
            e.insert(0, value)
            e.configure(state="readonly")
            e.grid(row=i, column=1, padx=10)
        ttk.Button(w, text="Close and wipe", command=w.destroy).grid(columnspan=2, pady=10)
        w.grab_set()

    def submit() -> None:
        payload, err = validate({k: v[k].get() for k in ("name", "contact", "product", "role")})
        if err:
            status.set(err)
            return
        boss = {"phone": v["boss_phone"].get().strip(), "password": v["boss_password"].get(), "code": v["code"].get().strip()}
        status.set("Working...")
        root.update_idletasks()
        try:
            out = create_staff_account(v["server"].get().strip(), boss, payload, production=production)
        except Refused as e:
            status.set(str(e))
            return
        except Exception:  # never show an exception: it may carry an address
            status.set("The server did not answer. Nothing was created.")
            return
        finally:
            v["code"].set("")  # a code is good for one use
        status.set("Created. Fill the next one in if you need to.")
        who = v["contact"].get().strip()
        for k in ("name", "contact"):
            v[k].set("")
        show_secrets(out, who)

    ttk.Button(f, text="Create account", command=submit).grid(row=n + 2, column=1, sticky="e", pady=8)
    ttk.Label(f, textvariable=status, wraplength=380, foreground="#a00").grid(row=n + 3, columnspan=2, sticky="w")
    root.mainloop()


if __name__ == "__main__":
    run("--production" in sys.argv[1:])
