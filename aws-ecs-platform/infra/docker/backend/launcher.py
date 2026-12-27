import asyncio
import json
import os
from pathlib import Path
import sys
import time
import urllib.request


def health(mode):
    if mode == "backend":
        with urllib.request.urlopen("http://127.0.0.1:8000/health", timeout=5) as response:
            return response.status == 200
    stamps = [Path(f"/tmp/platform-worker/ready-{number}") for number in range(int(os.environ.get("PLATFORM_WORKER_PROCESSES", "1")))]
    return all(stamp.exists() and time.time() - stamp.stat().st_mtime < 45 for stamp in stamps)


async def smoke():
    targets = json.loads(os.environ["PLATFORM_PROBE_TARGETS"])
    if not any(targets["http"].values()) and not targets["workers"]:
        raise RuntimeError("No functional probe targets were supplied")
    from saq import Queue
    for name, hosts in targets["http"].items():
        port, path = {"backend": (8000, "/health"), "litellm": (4000, "/health/readiness"), "collabora": (9980, "/hosting/discovery")}[name]
        for host in hosts:
            headers = {"Authorization": "Bearer " + os.environ["LITELLM_MASTER_KEY"]} if name == "litellm" else {}
            request = urllib.request.Request(f"http://{host}:{port}{path}", headers=headers)
            with urllib.request.urlopen(request, timeout=10) as response:
                if response.status != 200:
                    raise RuntimeError(f"{name} readiness failed")
            if name == "litellm":
                request = urllib.request.Request(f"http://{host}:{port}/v1/models", headers=headers)
                with urllib.request.urlopen(request, timeout=10) as response:
                    if not json.load(response).get("data"):
                        raise RuntimeError("LiteLLM model configuration is empty")
            if name == "collabora":
                from document_converter import Converter
                result = await asyncio.wait_for(Converter(host=host, port=port, timeout=30).convert({
                    "name": "platform-readiness.rtf",
                    "file_contents": b"{\\rtf1\\ansi Platform infrastructure readiness probe.}",
                }), timeout=45)
                if not result or not result.content.startswith(b"%PDF"):
                    raise RuntimeError("Collabora failed the sample-to-PDF conversion")
    for name in ["app_submissions", "app_documents"]:
        if not targets["workers"]:
            continue
        queue = Queue.from_url(os.environ["REDIS_URL"], name=name)
        try:
            expected, seen = set(targets["workers"]), set()
            for _ in range(max(20, len(expected) * 20)):
                job = await queue.enqueue("platform_probe", timeout=30, ttl=120, retries=0)
                await job.refresh(until_complete=45)
                if str(job.status.value) != "complete":
                    raise RuntimeError("Worker queue probe did not complete")
                seen.add(job.result["task"])
                if expected <= seen:
                    break
            else:
                raise RuntimeError("Not every worker task processed a queue probe")
        finally:
            await queue.disconnect()
    print("Requested functional service probes passed.")


def main():
    mode = sys.argv[1]
    if mode == "health":
        sys.exit(0 if health(sys.argv[2]) else 1)
    if mode == "backend":
        os.execvp("litestar", ["litestar", "run", "--host", "0.0.0.0", "--port", "8000"])
    if mode == "smoke":
        asyncio.run(asyncio.wait_for(smoke(), timeout=900))
    elif mode == "worker":
        from worker import supervise
        sys.exit(asyncio.run(supervise([sys.executable, __file__, "worker-process"])))
    elif mode == "worker-process":
        from worker import run
        asyncio.run(run())
    else:
        raise SystemExit("Unknown runtime mode")


if __name__ == "__main__":
    main()
