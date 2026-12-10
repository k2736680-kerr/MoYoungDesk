#!/usr/bin/env python3
"""Apply gitignored MO YOUNG server config to the local client options.

Reads either:
  - local/server-config.secret  (reversed-base64 JSON: host/relay/api/key)
  - env MOYOUNG_SERVER_CONFIG   (same string)

Writes Config2 options for the current OS without printing the key.
Does not commit anything; keep secrets under /local/ (gitignored).

Usage:
  python3 tools/apply_local_server_config.py
  python3 tools/apply_local_server_config.py --print-hosts   # host/relay/api only
  python3 tools/apply_local_server_config.py --bundle-resources /path/to/App.app/Contents/Resources
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SECRET_CANDIDATES = [
    ROOT / "local" / "server-config.secret",
    ROOT / "server-config.secret",
]


def decode_server_config(msg: str) -> dict:
    msg = msg.strip()
    if not msg:
        raise SystemExit("empty server config")
    try:
        data = json.loads(msg)
    except json.JSONDecodeError:
        rev = msg[::-1]
        raw = base64.b64decode(rev + ("=" * (-len(rev) % 4)))
        data = json.loads(raw.decode("utf-8"))
    for k in ("host", "relay", "api", "key"):
        if k not in data:
            raise SystemExit(f"missing field: {k}")
    return {k: str(data[k]).strip() for k in ("host", "relay", "api", "key")}


def load_secret() -> str:
    env = os.environ.get("MOYOUNG_SERVER_CONFIG", "").strip()
    if env:
        return env
    for p in SECRET_CANDIDATES:
        if p.is_file():
            return p.read_text(encoding="utf-8").strip()
    raise SystemExit(
        "No server config found. Put the reversed-base64 string in "
        "local/server-config.secret or set MOYOUNG_SERVER_CONFIG."
    )


def config2_path() -> Path:
    home = Path.home()
    # Match hbb_common ORG=com.moyoung + APP_NAME="MoYoungDesk"
    # (isolated from official RustDesk com.carriez.* / RustDesk2.toml)
    if sys.platform == "darwin":
        return home / "Library/Preferences/com.moyoung.MoYoungDesk" / "MoYoungDesk2.toml"
    if sys.platform.startswith("win"):
        appdata = Path(os.environ.get("APPDATA", str(home)))
        return appdata / "MoYoungDesk" / "MoYoungDesk2.toml"
    # Linux XDG
    xdg = Path(os.environ.get("XDG_CONFIG_HOME", home / ".config"))
    return xdg / "MoYoungDesk" / "MoYoungDesk2.toml"


def write_options(cfg: dict) -> Path:
    path = config2_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    # Minimal Config2 toml — only options we need. App merges on next start.
    # Do not log key.
    lines = [
        "rendezvous_server = ''",
        "nat_type = 0",
        "serial = 0",
        "unlock_pin = ''",
        "",
        "[options]",
        f"custom-rendezvous-server = '{cfg['host']}'",
        f"relay-server = '{cfg['relay']}'",
        f"api-server = '{cfg['api']}'",
        f"key = '{cfg['key']}'",
        "",
    ]
    path.write_text("\n".join(lines), encoding="utf-8")
    os.chmod(path, 0o600)
    return path


def bundle_resources(resources: Path, secret: str) -> Path:
    resources.mkdir(parents=True, exist_ok=True)
    dest = resources / "server-config.secret"
    dest.write_text(secret.strip() + "\n", encoding="utf-8")
    os.chmod(dest, 0o600)
    return dest


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--print-hosts", action="store_true", help="Print host/relay/api only")
    ap.add_argument(
        "--bundle-resources",
        type=Path,
        help="Copy secret into app Resources for baked installers",
    )
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    secret = load_secret()
    cfg = decode_server_config(secret)

    if args.print_hosts:
        print(f"host={cfg['host']}")
        print(f"relay={cfg['relay']}")
        print(f"api={cfg['api']}")
        print("key=<redacted>")
        return

    if args.bundle_resources:
        if args.dry_run:
            print(f"would bundle into {args.bundle_resources / 'server-config.secret'}")
        else:
            dest = bundle_resources(args.bundle_resources, secret)
            print(f"bundled secret -> {dest}")
        return

    if args.dry_run:
        print(f"would write Config2 -> {config2_path()}")
        print(f"host={cfg['host']} relay={cfg['relay']} api={cfg['api']} key=<redacted>")
        return

    path = write_options(cfg)
    print(f"applied server options -> {path}")
    print(f"host={cfg['host']}")
    print(f"relay={cfg['relay']}")
    print(f"api={cfg['api']}")
    print("key=<redacted>")


if __name__ == "__main__":
    main()
