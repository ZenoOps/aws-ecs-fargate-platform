from pathlib import Path
import subprocess

try:
    import litellm_proxy_extras
    candidates = [Path(litellm_proxy_extras.__file__).parent / "schema.prisma"]
except ImportError:
    candidates = []
candidates += [Path("/app/schema.prisma"), Path("/app/litellm/proxy/schema.prisma"), Path("/app/litellm/schema.prisma")]

schema = next((p for p in candidates if p.is_file() and any((p.parent / "migrations").glob("*/migration.sql"))), None)
if schema is None:
    raise SystemExit("Pinned LiteLLM image has no schema.prisma with a migrations folder beside it; "
                     "validate its migration command before deployment")
print(f"Applying LiteLLM migrations from {schema.parent / 'migrations'}")
subprocess.run(["prisma", "migrate", "deploy", "--schema", str(schema)], check=True, timeout=600)
