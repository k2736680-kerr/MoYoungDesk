#!/usr/bin/env python3
"""Minimal RustDesk-API-style mock for MO YOUNG Desk login/register E2E tests.

Endpoints (default port 21114):
  POST /api/login
  POST /api/register          (disable with --no-register)
  POST /api/currentUser
  GET  /api/login-options

Run:
  python3 tools/mock_api_server.py                 # register enabled
  python3 tools/mock_api_server.py --no-register   # 404 on /api/register
  python3 tools/mock_api_server.py --port 21114
"""

from __future__ import annotations

import argparse
import json
import secrets
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any, Dict
from urllib.parse import urlparse

USERS: Dict[str, Dict[str, Any]] = {}
TOKENS: Dict[str, str] = {}
LOCK = threading.Lock()


def _json(handler: BaseHTTPRequestHandler, code: int, body: dict) -> None:
    data = json.dumps(body).encode("utf-8")
    handler.send_response(code)
    handler.send_header("Content-Type", "application/json")
    handler.send_header("Content-Length", str(len(data)))
    handler.send_header("Access-Control-Allow-Origin", "*")
    handler.send_header("Access-Control-Allow-Headers", "*")
    handler.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
    handler.end_headers()
    handler.wfile.write(data)


class Handler(BaseHTTPRequestHandler):
    server_version = "MoYoungMockAPI/1.0"
    allow_register = True

    def log_message(self, fmt: str, *args) -> None:
        print(f"[mock-api] {self.address_string()} {fmt % args}")

    def _read_json(self) -> dict:
        length = int(self.headers.get("Content-Length", "0") or 0)
        raw = self.rfile.read(length) if length else b"{}"
        try:
            return json.loads(raw.decode("utf-8") or "{}")
        except json.JSONDecodeError:
            return {}

    def do_OPTIONS(self) -> None:  # noqa: N802
        _json(self, 204, {})

    def do_GET(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        if path == "/api/login-options":
            _json(self, 200, [])  # no OIDC in mock
            return
        _json(self, 404, {"error": "not found"})

    def do_POST(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        body = self._read_json()

        if path == "/api/register":
            if not self.allow_register:
                _json(self, 404, {"error": "not found"})
                return
            username = (body.get("username") or body.get("name") or "").strip()
            email = (body.get("email") or "").strip()
            password = body.get("password") or ""
            if len(username) < 3:
                _json(self, 400, {"error": "username too short"})
                return
            if "@" not in email:
                _json(self, 400, {"error": "invalid email"})
                return
            if len(password) < 6:
                _json(self, 400, {"error": "password too short"})
                return
            with LOCK:
                if username in USERS:
                    _json(self, 409, {"error": "username exists"})
                    return
                USERS[username] = {
                    "name": username,
                    "email": email,
                    "password": password,
                    "display_name": username,
                    "avatar": "",
                    "is_admin": False,
                }
            _json(
                self,
                200,
                {
                    "type": "registered",
                    "user": {
                        "name": username,
                        "email": email,
                        "display_name": username,
                        "avatar": "",
                        "is_admin": False,
                    },
                },
            )
            return

        if path == "/api/login":
            username = (body.get("username") or "").strip()
            password = body.get("password") or ""
            with LOCK:
                user = USERS.get(username)
                if not user or user["password"] != password:
                    _json(self, 401, {"error": "Invalid credentials"})
                    return
                token = secrets.token_urlsafe(24)
                TOKENS[token] = username
                payload = {
                    "type": "access_token",
                    "access_token": token,
                    "user": {
                        "name": user["name"],
                        "email": user.get("email", ""),
                        "display_name": user.get("display_name", user["name"]),
                        "avatar": user.get("avatar", ""),
                        "is_admin": user.get("is_admin", False),
                    },
                }
            _json(self, 200, payload)
            return

        if path == "/api/currentUser":
            auth = self.headers.get("Authorization", "")
            token = auth.replace("Bearer ", "").strip()
            with LOCK:
                username = TOKENS.get(token)
                if not username or username not in USERS:
                    _json(self, 401, {"error": "unauthorized"})
                    return
                user = USERS[username]
                _json(
                    self,
                    200,
                    {
                        "name": user["name"],
                        "email": user.get("email", ""),
                        "display_name": user.get("display_name", user["name"]),
                        "avatar": user.get("avatar", ""),
                        "is_admin": user.get("is_admin", False),
                    },
                )
            return

        if path == "/api/logout":
            _json(self, 200, {"ok": True})
            return

        _json(self, 404, {"error": "not found"})


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=21114)
    parser.add_argument(
        "--no-register",
        action="store_true",
        help="Return 404 on /api/register (unsupported-server path)",
    )
    args = parser.parse_args()
    Handler.allow_register = not args.no_register
    # Seed one account for login-only tests
    USERS["demo"] = {
        "name": "demo",
        "email": "demo@moyoung.local",
        "password": "demo1234",
        "display_name": "Demo",
        "avatar": "",
        "is_admin": False,
    }
    httpd = ThreadingHTTPServer((args.host, args.port), Handler)
    mode = "register OFF" if args.no_register else "register ON"
    print(f"MoYoung mock API on http://{args.host}:{args.port} ({mode})")
    print("Seed user: demo / demo1234")
    httpd.serve_forever()


if __name__ == "__main__":
    main()
