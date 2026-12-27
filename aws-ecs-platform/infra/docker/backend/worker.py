import asyncio
import fcntl
import importlib
import json
import os
from pathlib import Path
import signal
import sys
import time
import urllib.request

STATE = Path("/tmp/platform-worker")
PROCESS = os.environ.get("PLATFORM_WORKER_PROCESS", "0")


def task_arn():
    with urllib.request.urlopen(os.environ["ECS_CONTAINER_METADATA_URI_V4"] + "/task", timeout=5) as response:
        return json.load(response)["TaskARN"]


def set_protection(enabled):
    request = urllib.request.Request(
        os.environ["ECS_AGENT_URI"] + "/task-protection/v1/state",
        data=json.dumps({"ProtectionEnabled": enabled, "ExpiresInMinutes": 5}).encode(),
        headers={"Content-Type": "application/json"}, method="PUT",
    )
    with urllib.request.urlopen(request, timeout=5) as response:
        result = json.load(response)
        if result.get("error") or result.get("failures"):
            raise RuntimeError("ECS rejected task protection")


def resolve(function):
    if callable(function):
        return function
    if isinstance(function, tuple):
        return function[0], resolve(function[1])
    module, name = function.rsplit(".", 1)
    return getattr(importlib.import_module(module), name)


def hooks(configured):
    if configured is None:
        return []
    if isinstance(configured, str) or callable(configured):
        return [resolve(configured)]
    return [resolve(function) for function in configured]


async def call_hooks(configured, context):
    import inspect
    for function in hooks(configured):
        result = function(context)
        if inspect.isawaitable(result):
            await result


class ActiveJobs:

    def __init__(self):
        self.count = 0
        self.lock = asyncio.Lock()
        self.histogram = None

    def change(self, step):
        with (STATE / "lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            if step > 0:
                set_protection(True)
            self.count += step
            (STATE / f"active-{PROCESS}").write_text(str(self.count))
            if not any(int(path.read_text()) for path in STATE.glob("active-*")):
                set_protection(False)

    async def before(self, context):
        async with self.lock:
            await asyncio.to_thread(self.change, 1)
        context["platform_started"] = time.monotonic()

    async def after(self, context):
        started = context.pop("platform_started", None)
        if started is None:
            return
        from opentelemetry import metrics
        if self.histogram is None:
            self.histogram = metrics.get_meter("platform.worker").create_histogram("worker.job.duration", unit="s")
        self.histogram.record(time.monotonic() - started, {"function": context["job"].function})
        async with self.lock:
            await asyncio.to_thread(self.change, -1)


async def platform_probe(context):
    return {"task": os.environ["PLATFORM_TASK_ARN"]}


async def monitor(queues, ready, active, stop):
    import boto3
    from redis.asyncio import Redis
    redis = Redis.from_url(os.environ["REDIS_URL"])
    cloudwatch = boto3.client("cloudwatch")
    stack, arn = os.environ["PLATFORM_STACK"], os.environ["PLATFORM_TASK_ARN"]
    prefix = f"platform:{stack}:ready:"
    own = prefix + arn.rsplit("/", 1)[-1]
    try:
        while not stop.is_set():
            if len(ready) == len(queues):
                await redis.set(own, "1", ex=45)
                (STATE / f"ready-{PROCESS}").touch()
                if active.count:
                    await asyncio.to_thread(set_protection, True)
                if await redis.set(f"platform:{stack}:metric-publisher", arn, nx=True, ex=14):
                    workers = len([key async for key in redis.scan_iter(match=prefix + "*", count=50)])
                    queued = sum([await queue.count("queued") for queue in queues])
                    points = [{"MetricName": "ReadyWorkers", "Value": workers, "Unit": "Count", "Dimensions": [{"Name": "Stack", "Value": stack}]}]
                    if workers > 0:
                        points.append({"MetricName": "BacklogPerReadyWorker", "Value": queued / workers, "Unit": "Count", "Dimensions": [{"Name": "Stack", "Value": stack}]})
                    await asyncio.to_thread(cloudwatch.put_metric_data, Namespace="Platform/App", MetricData=points)
            try:
                await asyncio.wait_for(stop.wait(), timeout=15)
            except TimeoutError:
                pass
    finally:
        await redis.delete(own)
        await redis.aclose()


async def run():
    from saq import Worker
    from app.asgi import create_app
    from app.config.app import saq as config
    from app.server.plugins import saq as plugin
    os.environ["PLATFORM_TASK_ARN"] = await asyncio.to_thread(task_arn)
    application = create_app()
    ready, active, stop = set(), ActiveJobs(), asyncio.Event()
    queues, workers = [], []
    Worker.SIGNALS = []
    for queue_config in config.queue_configs:
        queue = plugin.get_queue(queue_config.name)
        queues.append(queue)
        async def startup(context, current=queue_config):
            await call_hooks(current.startup, context)
            ready.add(current.name)
        async def before(context, current=queue_config):
            await active.before(context)
            await call_hooks(current.before_process, context)
        async def after(context, current=queue_config):
            try:
                await call_hooks(current.after_process, context)
            finally:
                await active.after(context)
        workers.append(Worker(
            queue=queue, functions=[resolve(f) for f in queue_config.tasks] + [platform_probe],
            concurrency=queue_config.concurrency, cron_jobs=queue_config.scheduled_tasks,
            startup=startup, shutdown=hooks(queue_config.shutdown), before_process=before, after_process=after,
            shutdown_grace_period_s=90,
        ))
    loop = asyncio.get_running_loop()
    for sig in [signal.SIGTERM, signal.SIGINT]:
        loop.add_signal_handler(sig, stop.set)
    tasks = [asyncio.create_task(worker.start()) for worker in workers]
    tasks.append(asyncio.create_task(monitor(queues, ready, active, stop)))
    stopped = asyncio.create_task(stop.wait())
    try:
        done, _ = await asyncio.wait(tasks + [stopped], return_when=asyncio.FIRST_COMPLETED)
        for task in done:
            if task is not stopped:
                task.result()
                raise RuntimeError("Worker or metrics supervisor stopped unexpectedly")
    finally:
        stop.set()
        await asyncio.gather(*(worker.stop() for worker in workers))
        for task in tasks + [stopped]:
            task.cancel()
        await asyncio.gather(*tasks, stopped, return_exceptions=True)
        for queue in queues:
            await queue.disconnect()
        (STATE / f"ready-{PROCESS}").unlink(missing_ok=True)


async def supervise(command):
    STATE.mkdir(exist_ok=True)
    for path in STATE.iterdir():
        path.unlink()
    await asyncio.to_thread(set_protection, False)
    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in [signal.SIGTERM, signal.SIGINT]:
        loop.add_signal_handler(sig, stop.set)
    processes = [
        await asyncio.create_subprocess_exec(*command, env={**os.environ, "PLATFORM_WORKER_PROCESS": str(number)})
        for number in range(int(os.environ.get("PLATFORM_WORKER_PROCESSES", "1")))
    ]
    stopped = asyncio.create_task(stop.wait())
    exits = [asyncio.create_task(process.wait()) for process in processes]
    await asyncio.wait([stopped, *exits], return_when=asyncio.FIRST_COMPLETED)
    asked_to_stop = stop.is_set()
    stopped.cancel()
    for process in processes:
        if process.returncode is None:
            process.terminate()
    codes = await asyncio.gather(*exits)
    if not asked_to_stop:
        print(f"A worker process stopped unexpectedly (exit codes {codes})", file=sys.stderr, flush=True)
    return 0 if asked_to_stop and not any(codes) else 1
