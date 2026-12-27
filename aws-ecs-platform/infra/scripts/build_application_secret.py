#!/usr/bin/env python3
import argparse
import json
import os
import re
import sys
from pathlib import Path

STACK = Path(__file__).resolve().parents[1]


def required_keys(tfvars: Path) -> list[str]:
    text = tfvars.read_text(encoding="utf-8")
    match = re.search(r"^\s*application_secret_keys\s*=\s*\[(.*?)\]", text, re.S | re.M)
    if not match:
        raise SystemExit(f"application_secret_keys not found in {tfvars}")
    lines = [line.split("#", 1)[0] for line in match.group(1).splitlines()]
    return re.findall(r'"([A-Za-z0-9_]+)"', "\n".join(lines))


def read_env(path: Path) -> dict[str, str]:
    values = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, _, value = line.partition("=")
        name = name.removeprefix("export ").strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        else:
            value = re.split(r"\s+#", value, maxsplit=1)[0].strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
            raise SystemExit(f"Invalid variable name in {path}; check the line starting {name[:20]!r}.")
        values[name] = value
    return values


def terraform_sets(names: set[str]) -> set[str]:
    sources = "\n".join(
        path.read_text(encoding="utf-8")
        for path in STACK.rglob("*.tf")
        if ".terraform" not in path.parts and "bootstrap" not in path.parts and path.name != "variables.tf"
    )
    return {name for name in names if re.search(rf"\b{re.escape(name)}\b", sources)}


def main() -> int:
    parser = argparse.ArgumentParser(description="Build the JSON for the ecs-platform-test/application secret from an env file.")
    parser.add_argument("--env-file", type=Path, required=True, help="NAME=value file (keep it outside the repository)")
    parser.add_argument("--tfvars", type=Path, default=STACK / "terraform.tfvars")
    parser.add_argument("--output", type=Path, required=True, help="JSON file to write (keep it outside the repository)")
    args = parser.parse_args()

    keys = required_keys(args.tfvars)
    env = read_env(args.env_file)
    secret = {key: env.get(key, "") for key in keys}

    descriptor = os.open(args.output, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
        json.dump(secret, stream, indent=2)
        stream.write("\n")
    os.chmod(args.output, 0o600)

    extra = set(env) - set(keys)
    set_by_stack = terraform_sets(extra)
    unused = sorted(extra - set_by_stack)
    report = [
        f"Wrote {len(keys)} keys to {args.output} (mode 0600).",
        ("Not in the env file, written as \"\": " + " ".join(k for k in keys if k not in env)) if any(k not in env for k in keys) else "",
        ("Empty values (fill in, or confirm empty is right): " + " ".join(k for k in keys if k in env and not env[k])) if any(k in env and not env[k] for k in keys) else "",
        ("Left out, Terraform sets these: " + " ".join(sorted(set_by_stack))) if set_by_stack else "",
        ("Left out, NOT read by any container (add to application_secret_keys to use them): " + " ".join(unused)) if unused else "",
    ]
    print("\n".join(line for line in report if line), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
