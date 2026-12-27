#!/usr/bin/env python3
from __future__ import annotations

import argparse
import copy
import json
from pathlib import Path
import re

IMAGES = {"backend", "litellm", "collabora", "valkey", "fluentbit", "frontend"}
PINNED = re.compile(r"^[0-9]{12}\.dkr\.ecr\.eu-west-1\.amazonaws\.com/[a-z0-9/_-]+@sha256:[a-f0-9]{64}$")
REGISTER_FIELDS = [
    "family", "taskRoleArn", "executionRoleArn", "networkMode", "containerDefinitions", "volumes",
    "placementConstraints", "requiresCompatibilities", "cpu", "memory", "runtimePlatform",
    "ephemeralStorage", "pidMode", "ipcMode", "proxyConfiguration", "inferenceAccelerators",
]


class ReleaseError(RuntimeError):
    pass


def register_args(definition):
    return {key: copy.deepcopy(definition[key]) for key in REGISTER_FIELDS if definition.get(key) not in (None, [], {})}


def check_inputs(images):
    if set(images) != IMAGES:
        raise ReleaseError("Supply all six images: " + ", ".join(sorted(IMAGES)))
    unpinned = sorted(name for name, uri in images.items() if not PINNED.match(uri))
    if unpinned:
        raise ReleaseError("Images must be private eu-west-1 ECR images pinned by sha256 digest: " + ", ".join(unpinned))


def render(template, images, placeholders):
    args = register_args(template)
    by_repository = {uri.split("@", 1)[0]: uri for uri in images.values()}
    for container in args["containerDefinitions"]:
        repository, _, tag = container["image"].rpartition(":")
        if tag != placeholders["image_tag"] or repository not in by_repository:
            raise ReleaseError(f"{args['family']}/{container['name']}: expected a template image on "
                               f"':{placeholders['image_tag']}' in one of this stack's repositories")
        container["image"] = by_repository[repository]
    return args


def describe(ecs, arn):
    response = ecs.describe_task_definition(taskDefinition=arn, include=["TAGS"])
    return response["taskDefinition"], response.get("tags", [])


def register(ecs, args, template_tags):
    tags = [tag for tag in template_tags if not tag["key"].startswith("aws:")]
    if tags:
        return ecs.register_task_definition(**args, tags=tags)["taskDefinition"]["taskDefinitionArn"]
    return ecs.register_task_definition(**args)["taskDefinition"]["taskDefinitionArn"]


def release(ecs, manifest, images):
    check_inputs(images)
    placeholders = manifest["template"]
    result = copy.deepcopy(manifest)
    services = manifest["services"]
    described = ecs.describe_services(cluster=manifest["cluster"], services=[spec["arn"] for spec in services.values()])
    if described.get("failures") or len(described.get("services", [])) != len(services):
        raise ReleaseError("Cannot describe every service; apply the final Terraform stage first")
    running = {service["serviceArn"]: service["taskDefinition"] for service in described["services"]}

    for key, spec in services.items():
        arn = revision(ecs, spec["task_definition"], running[spec["arn"]], images, placeholders)
        result["services"][key]["task_definition"] = arn
        print(f"{key}: {arn.rsplit('/', 1)[-1]}")
    for name, template_arn in manifest["tasks"].items():
        family = template_arn.rsplit("/", 1)[-1].rsplit(":", 1)[0]
        arn = revision(ecs, template_arn, family, images, placeholders)
        result["tasks"][name] = arn
        print(f"{name}: {arn.rsplit('/', 1)[-1]}")
    return result


def revision(ecs, template_arn, compare_to, images, placeholders):
    template, tags = describe(ecs, template_arn)
    args = render(template, images, placeholders)
    existing = describe(ecs, compare_to)[0]
    if register_args(existing) == args:
        return existing["taskDefinitionArn"]
    return register(ecs, args, tags)


def main():
    parser = argparse.ArgumentParser(description="Register this release's task definition revisions from Terraform's templates.")
    parser.add_argument("--manifest", type=Path, required=True, help="Saved `terraform output -json deployment`")
    parser.add_argument("--images", type=Path, required=True, help="Image file written by the release workflow's Build and push images step")
    parser.add_argument("--output", type=Path, required=True, help="Release manifest to write")
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    images = json.loads(args.images.read_text())["image_uris"]
    import boto3
    ecs = boto3.client("ecs", region_name=manifest["region"])
    try:
        result = release(ecs, manifest, images)
    except ReleaseError as error:
        raise SystemExit(f"::error::{error}")
    args.output.write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    main()
