"""Real Auth and PostgREST in a disposable Supabase instance."""
import base64
import hashlib
import hmac
import json
import os
import struct
from time import sleep, time
from urllib.parse import parse_qs, urlparse
from html.parser import HTMLParser
import urllib.error
import urllib.request

PORT = int(os.environ.get("VACUNAPLUS_TEST_API_PORT", "54321"))
BASE = f"http://127.0.0.1:{PORT}"
KEY = os.environ.get("PUBLISHABLE_KEY") or os.environ.get("ANON_KEY")


def request(path, data=None, token=None, method=None, *, origin=None):
    assert KEY, "Falta la clave publicable local"
    headers = {"apikey": KEY, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if origin:
        headers["Origin"] = origin
    req = urllib.request.Request(
        BASE + path, data=None if data is None else json.dumps(data).encode(),
        headers=headers, method=method,
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as response:
        raw = response.read()
        return response.code, json.loads(raw) if raw else None


def ok(path, data=None, token=None, method=None):
    status, result = request(path, data, token, method)
    assert status in (200, 204), (path, status)
    return result


def login(email, password):
    return ok("/auth/v1/token?grant_type=password", {"email": email, "password": password})


def totp(secret):
    key = base64.b32decode(secret.upper() + "=" * (-len(secret) % 8))
    message = struct.pack(">Q", int(time()) // 30)
    signature = hmac.new(key, message, hashlib.sha1).digest()
    offset = signature[-1] & 15
    return f"{(int.from_bytes(signature[offset:offset+4], 'big') & 0x7fffffff) % 1000000:06d}"


def step_up(session):
    token = session["access_token"]
    status, factor = request("/auth/v1/factors", {"factor_type": "totp"}, token)
    assert status in (200, 201), ("enroll", status)
    path = "/auth/v1/factors/" + factor["id"]
    challenge = ok(path + "/challenge", {}, token)
    verified = ok(path + "/verify", {
        "challenge_id": challenge["id"], "code": totp(factor["totp"]["secret"]),
    }, token)
    assert verified["access_token"] != token
    return verified


def rpc(name, data, token):
    return ok("/rest/v1/rpc/" + name, data, token)


def denied(name, data, token):
    status, _ = request("/rest/v1/rpc/" + name, data, token)
    assert status in (401, 403, 404), (name, status)


class InvitationLink(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            href = dict(attrs).get("href", "")
            if parse_qs(urlparse(href).query).get("type") == ["invite"]:
                self.links.append(href)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def accept_local_invitation(email, web_origin):
    port = int(os.environ.get("VACUNAPLUS_TEST_MAIL_PORT", "54324"))
    mailbox = f"http://127.0.0.1:{port}/api/v1"

    def message(path):
        with urllib.request.urlopen(mailbox + path, timeout=10) as response:
            return json.load(response)

    matched = None
    for _ in range(12):
        matched = next(
            (row for row in message("/messages")["messages"]
             if any(entry["Address"] == email for entry in row["To"])), None,
        )
        if matched is not None:
            break
        sleep(0.25)
    assert matched is not None, "La invitación no llegó al buzón local"
    parser = InvitationLink()
    parser.feed(message("/message/" + matched["ID"])["HTML"])
    assert len(parser.links) == 1, "Cantidad inesperada de enlaces de invitación"
    url = urlparse(parser.links[0])
    assert url.scheme == "http" and url.hostname in ("localhost", "127.0.0.1")
    assert url.port == PORT and url.path == "/auth/v1/verify"
    try:
        urllib.request.build_opener(NoRedirect).open(url.geturl(), timeout=10)
    except urllib.error.HTTPError as response:
        assert response.code in (302, 303), "Auth no redirigió tras la invitación"
        landing = urlparse(response.headers["Location"])
    else:
        raise AssertionError("Auth no emitió la respuesta de invitación esperada")
    assert f"{landing.scheme}://{landing.netloc}" == web_origin
    token = parse_qs(landing.fragment).get("access_token")
    assert token and len(token) == 1, "Auth no emitió sesión de invitación"
    return token[0]
