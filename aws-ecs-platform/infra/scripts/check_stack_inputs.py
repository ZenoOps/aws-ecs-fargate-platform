#!/usr/bin/env python3
from pathlib import Path
import sys

import hcl2

STAGES = {"bootstrap": "infra/bootstrap", "final": "infra"}


def main():
    stage = sys.argv[1] if len(sys.argv) == 2 else ""
    if stage not in STAGES:
        raise SystemExit("usage: check_stack_inputs.py bootstrap|final")
    path = Path(STAGES[stage]) / "terraform.tfvars"
    if not path.is_file():
        raise SystemExit(f"Commit the configured {path} so the workflow can read it.")
    try:
        with path.open() as source:
            settings = hcl2.load(source)
    except Exception:
        raise SystemExit(f"Invalid HCL in {path}; input contents are not logged.")
    required = ["project", "environment"]
    if stage == "bootstrap":
        required.extend(["hosted_zone_id", "signoz_ami_id"])
    if not isinstance(settings, dict) or any(not settings.get(key) for key in required):
        raise SystemExit(f"Set the required inputs in {path}: " + ", ".join(required))
    if settings["environment"] != "test" or settings.get("aws_region", "eu-west-1") != "eu-west-1":
        raise SystemExit("This workflow targets the Platform test stack in eu-west-1.")


if __name__ == "__main__":
    main()
