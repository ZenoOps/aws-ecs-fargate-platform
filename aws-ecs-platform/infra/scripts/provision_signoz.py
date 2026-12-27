#!/usr/bin/env python3
from __future__ import annotations

import argparse
import copy
import json
from pathlib import Path
import secrets
import shutil
import socket
import string
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

INFRA = Path(__file__).resolve().parents[1]
RULE_SOURCE = INFRA / "assets/signoz/alerts"
DASHBOARD_SOURCE = INFRA / "assets/signoz/dashboards"
CHANNEL_NAME = "platform-operations-slack"
CHANNEL_DISPLAY_NAME = "Platform operations (Slack)"
PASSWORD_SYMBOLS = "-_.!@#%"


class SignozError(RuntimeError):
    pass


def load_rules(source=RULE_SOURCE):
    rules = [json.loads(path.read_text()) for path in sorted(source.glob("*.json"))]
    for rule in rules:
        if rule.get("schemaVersion") != "v2alpha1":
            raise SignozError(f"Alert rule {rule.get('alert')!r} is not in the v2alpha1 format SigNoz v0.152.0 requires")
    names = [rule["alert"] for rule in rules]
    duplicates = sorted({name for name in names if names.count(name) > 1})
    if duplicates:
        raise SignozError(f"Duplicate alert names: {duplicates}")
    return rules


def with_channel(rule, channel):
    payload = copy.deepcopy(rule)
    for threshold in payload["condition"]["thresholds"]["spec"]:
        threshold["channels"] = [channel]
    return payload


def load_dashboards(source=DASHBOARD_SOURCE):
    dashboards = [json.loads(path.read_text()) for path in sorted(source.glob("*.json"))]
    for dashboard in dashboards:
        if dashboard.get("schemaVersion") != "v6" or not dashboard.get("name"):
            raise SignozError(f"Dashboard {dashboard.get('name')!r} is not a named v6 dashboard")
    return dashboards


def generate_password(length=32):
    alphabet = string.ascii_letters + string.digits + PASSWORD_SYMBOLS
    required = [secrets.choice(string.ascii_lowercase), secrets.choice(string.ascii_uppercase),
                secrets.choice(string.digits), secrets.choice(PASSWORD_SYMBOLS)]
    chars = required + [secrets.choice(alphabet) for _ in range(length - len(required))]
    secrets.SystemRandom().shuffle(chars)
    return "".join(chars)


class Signoz:
    def __init__(self, base_url):
        self.base_url = base_url.rstrip("/")
        self.token = None

    def call(self, method, path, body=None, query=None, auth=True):
        url = self.base_url + path
        if query:
            url += "?" + urllib.parse.urlencode(query)
        headers = {"Accept": "application/json"}
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        if auth:
            headers["Authorization"] = f"Bearer {self.token}"
        request = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                raw = response.read()
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")[:500]
            raise SignozError(f"{method} {path} -> HTTP {error.code}: {detail}") from None
        payload = json.loads(raw) if raw else {}
        return payload.get("data", payload) if isinstance(payload, dict) else payload

    def healthy(self):
        try:
            self.call("GET", "/api/v1/health", auth=False)
            return True
        except (OSError, SignozError, ValueError):
            return False

    def setup_completed(self):
        return bool(self.call("GET", "/api/v1/version", auth=False).get("setupCompleted"))

    def register(self, email, password, org):
        self.call("POST", "/api/v1/register", auth=False, body={
            "name": "Platform operations", "email": email, "password": password,
            "orgDisplayName": org, "orgName": org})

    def login(self, email, password):
        context = self.call("GET", "/api/v2/sessions/context", auth=False,
                            query={"email": email, "ref": self.base_url})
        orgs = context.get("orgs") or []
        if len(orgs) != 1:
            raise SignozError(f"Expected one SigNoz organization for the admin, found {len(orgs)}")
        token = self.call("POST", "/api/v2/sessions/email_password", auth=False,
                          body={"email": email, "password": password, "orgId": orgs[0]["id"]})
        self.token = token["accessToken"]

    def list_all(self, path, key, query=None):
        items, offset = [], 0
        while True:
            page = self.call("GET", path, query={**(query or {}), "limit": 200, "offset": offset})
            batch = page.get(key) or []
            items.extend(batch)
            offset += len(batch)
            if not batch or offset >= int(page.get("total", 0)):
                return items


def ensure_admin(api, sm, secret_arn, default_email, org):
    stored = read_secret(sm, secret_arn)
    completed = api.setup_completed()
    if stored is None:
        if completed:
            raise SignozError("SigNoz already has an admin that is not in the admin secret. "
                              "Store that login as JSON {\"email\", \"password\"} in the secret, then re-run.")
        credentials = {"email": default_email, "password": generate_password()}
        sm.put_secret_value(SecretId=secret_arn, SecretString=json.dumps(credentials))
        api.register(credentials["email"], credentials["password"], org)
        print(f"Created SigNoz admin {credentials['email']} (password stored in Secrets Manager)")
    else:
        credentials = json.loads(stored)
        if not completed:
            api.register(credentials["email"], credentials["password"], org)
            print(f"Recreated SigNoz admin {credentials['email']} from Secrets Manager")
    api.login(credentials["email"], credentials["password"])


def ensure_channel(api, webhook):
    body = {"config": {"kind": "slack", "spec": {"apiUrl": webhook, "sendResolved": True}}}
    existing = [c for c in api.list_all("/api/v2/notification_channels", "channels", {"kind": "slack"})
                if c["name"] == CHANNEL_NAME]
    if existing:
        api.call("PUT", f"/api/v2/notification_channels/{existing[0]['id']}", body=body)
        print(f"Updated notification channel {CHANNEL_DISPLAY_NAME}")
    else:
        api.call("POST", "/api/v2/notification_channels",
                 body={**body, "name": CHANNEL_NAME, "displayName": CHANNEL_DISPLAY_NAME})
        print(f"Created notification channel {CHANNEL_DISPLAY_NAME}")


def sync_rules(api, rules):
    existing = {rule["alert"]: rule["id"] for rule in api.list_all("/api/v3/rules", "rules")}
    for rule in rules:
        payload = with_channel(rule, CHANNEL_DISPLAY_NAME)
        if payload["alert"] in existing:
            api.call("PUT", f"/api/v2/rules/{existing[payload['alert']]}", body=payload)
            print(f"Updated alert rule: {payload['alert']}")
        else:
            api.call("POST", "/api/v2/rules", body=payload)
            print(f"Created alert rule: {payload['alert']}")


def sync_dashboards(api, dashboards):
    existing = {d["name"]: d for d in api.list_all("/api/v2/dashboards", "dashboards")}
    for dashboard in dashboards:
        current = existing.get(dashboard["name"])
        if current and current.get("legacy"):
            raise SignozError(f"Dashboard {dashboard['name']} exists in the legacy v1 schema; remove it first")
        if current:
            api.call("PUT", f"/api/v2/dashboards/{current['id']}", body=dashboard)
            print(f"Updated dashboard: {dashboard['name']}")
        else:
            api.call("POST", "/api/v2/dashboards", body=dashboard)
            print(f"Created dashboard: {dashboard['name']}")


def read_secret(sm, arn):
    try:
        value = sm.get_secret_value(SecretId=arn).get("SecretString")
    except sm.exceptions.ResourceNotFoundException:
        return None
    return value.strip() if value and value.strip() else None


def read_webhook(sm, arn):
    webhook = read_secret(sm, arn)
    if webhook is None:
        raise SignozError(f"Put the Slack incoming-webhook URL in {arn} first (see infra/README.md).")
    if not webhook.startswith("https://hooks.slack.com/"):
        raise SignozError(f"The value in {arn} is not a Slack incoming-webhook URL (https://hooks.slack.com/...).")
    return webhook


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


class PortForward:

    def __init__(self, region, instance_id, wait):
        self.region, self.instance_id, self.wait = region, instance_id, wait
        self.port = free_port()
        self.process = None

    def _start(self):
        self.process = subprocess.Popen(
            ["aws", "ssm", "start-session", "--region", self.region, "--target", self.instance_id,
             "--document-name", "AWS-StartPortForwardingSession",
             "--parameters", json.dumps({"portNumber": ["8080"], "localPortNumber": [str(self.port)]})],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def __enter__(self):
        missing = [tool for tool in ("aws", "session-manager-plugin") if shutil.which(tool) is None]
        if missing:
            raise SignozError(f"Install {' and '.join(missing)} to reach SigNoz through SSM port forwarding")
        api = Signoz(f"http://127.0.0.1:{self.port}")
        deadline = time.monotonic() + self.wait
        self._start()
        while time.monotonic() < deadline:
            if api.healthy():
                return api
            if self.process.poll() is not None:
                time.sleep(15)
                self._start()
            time.sleep(5)
        self.__exit__()
        raise SignozError(f"SigNoz on {self.instance_id} was not healthy through SSM within {self.wait}s")

    def __exit__(self, *_):
        if self.process and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.process.kill()


def main(argv=None):
    parser = argparse.ArgumentParser(description="Provision the Platform SigNoz: first admin, Slack channel, alert rules and dashboards.")
    parser.add_argument("--foundation", type=Path, help="Optional saved `terraform output -json foundation` file")
    parser.add_argument("--admin-email", help="Admin login created on the first run (default signoz-admin@<application domain>)")
    parser.add_argument("--wait", type=int, default=900, help="Seconds to wait for SigNoz to become healthy")
    parser.add_argument("--check", action="store_true", help="Validate the rule and dashboard files only; no AWS calls")
    args = parser.parse_args(argv)

    rules, dashboards = load_rules(), load_dashboards()
    if args.check:
        print(f"{len(rules)} alert rules and {len(dashboards)} dashboards are valid")
        return 0

    if args.foundation:
        foundation = json.loads(args.foundation.read_text())
    else:
        foundation = json.loads(subprocess.check_output(
            ["terraform", f"-chdir={INFRA / 'bootstrap'}", "output", "-json", "foundation"], text=True))
    signoz = foundation["signoz"]
    import boto3
    sm = boto3.Session(region_name=foundation["region"]).client("secretsmanager")
    webhook = read_webhook(sm, signoz["slack_secret_arn"])

    with PortForward(foundation["region"], signoz["instance_id"], args.wait) as api:
        ensure_admin(api, sm, signoz["admin_secret_arn"],
                     args.admin_email or f"signoz-admin@{foundation['application_domain']}", foundation["stack"])
        ensure_channel(api, webhook)
        sync_rules(api, rules)
        sync_dashboards(api, dashboards)
    print(f"SigNoz provisioned: {len(rules)} alert rules and {len(dashboards)} dashboards notify {CHANNEL_DISPLAY_NAME}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SignozError as error:
        sys.exit(f"ERROR: {error}")
