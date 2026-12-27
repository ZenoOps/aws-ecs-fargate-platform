from __future__ import annotations

import json
import os
import urllib.request

MAX_ATTEMPTS = int(os.environ.get("MAX_ATTEMPTS", "40"))
CALLBACK_DELAY = int(os.environ.get("CALLBACK_DELAY", "15"))


def probe(url):
    try:
        with urllib.request.urlopen(url, timeout=5) as response:
            return response.status == 200
    except Exception:
        return False


def green_task_ips(ecs, cluster, service_arn, revision_arn):
    revisions = ecs.describe_service_revisions(serviceRevisionArns=[revision_arn]).get("serviceRevisions", [])
    if not revisions:
        return []
    definition = revisions[0]["taskDefinition"]
    service_name = service_arn.rsplit("/", 1)[-1]
    arns = ecs.list_tasks(cluster=cluster, serviceName=service_name, desiredStatus="RUNNING").get("taskArns", [])
    if not arns:
        return []
    ips = []
    for task in ecs.describe_tasks(cluster=cluster, tasks=arns).get("tasks", []):
        if task.get("taskDefinitionArn") != definition or task.get("lastStatus") != "RUNNING":
            continue
        ip = next((d["value"] for a in task.get("attachments", []) for d in a.get("details", [])
                   if d.get("name") == "privateIPv4Address"), None)
        if ip:
            ips.append(ip)
    return ips


def check(event, ecs, cluster, checks, probe_fn=probe):
    details = event.get("executionDetails", {})
    attempt = int((event.get("hookDetails") or {}).get("attempt", 0)) + 1
    service_arn = details["serviceArn"]
    service = service_arn.rsplit("/", 1)[-1]
    target = checks.get(service)
    if not target:
        print(json.dumps({"stage": event.get("lifecycleStage"), "service": service, "error": "no health check configured"}))
        return {"hookStatus": "FAILED"}
    try:
        expected = ecs.describe_services(cluster=cluster, services=[service_arn])["services"][0]["desiredCount"]
        ips = green_task_ips(ecs, cluster, service_arn, details["targetServiceRevisionArn"])
        healthy = [ip for ip in ips if probe_fn(f"http://{ip}:{target['port']}{target['path']}")]
        ready = len(ips) >= max(1, expected) and len(healthy) == len(ips)
        status = {"expected": expected, "green_tasks": len(ips), "healthy": len(healthy)}
    except Exception as error:
        ready, status = False, {"error": type(error).__name__}
    print(json.dumps({"stage": event.get("lifecycleStage"), "service": service, "attempt": attempt, **status}))
    if ready:
        return {"hookStatus": "SUCCEEDED"}
    if attempt >= MAX_ATTEMPTS:
        return {"hookStatus": "FAILED"}
    return {"hookStatus": "IN_PROGRESS", "callBackDelay": CALLBACK_DELAY, "hookDetails": {"attempt": attempt}}


def handler(event, context):
    import boto3
    return check(event, boto3.client("ecs"), os.environ["CLUSTER_ARN"], json.loads(os.environ["HEALTH_CHECKS"]))
