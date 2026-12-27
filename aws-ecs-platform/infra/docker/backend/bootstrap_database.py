import asyncio
import json
import os
import secrets
from urllib.parse import quote


def read_or_create(client, arn, factory):
    try:
        return json.loads(client.get_secret_value(SecretId=arn)["SecretString"]), False
    except client.exceptions.ResourceNotFoundException:
        return factory(), True


async def initialize():
    import asyncpg
    import boto3
    sm = boto3.client("secretsmanager")
    admin = json.loads(sm.get_secret_value(SecretId=os.environ["RDS_ADMIN_SECRET"])["SecretString"])
    host = os.environ["RDS_HOST"]
    connection = await asyncpg.connect(host=host, user=admin["username"], password=admin["password"], database="postgres", ssl="require", timeout=30)
    try:
        await connection.execute("SELECT pg_advisory_lock(748203190)")
        for database, role, variable, driver in [
            ("app", "app_user", "BACKEND_DB_SECRET", "postgresql+asyncpg"),
            ("litellm", "litellm_app", "LITELLM_DB_SECRET", "postgresql"),
        ]:
            arn = os.environ[variable]
            def factory():
                password = secrets.token_urlsafe(36)
                tls = "ssl=require" if database == "app" else "sslmode=require"
                return {"username": role, "password": password,
                        "database_url": f"{driver}://{role}:{quote(password, safe='')}@{host}:5432/{database}?{tls}",
                        **({"master_key": "sk-" + secrets.token_urlsafe(40)} if database == "litellm" else {})}
            credentials, created = read_or_create(sm, arn, factory)
            password_sql = credentials["password"].replace("'", "''")
            if not await connection.fetchval("SELECT 1 FROM pg_roles WHERE rolname=$1", role):
                await connection.execute(f'CREATE ROLE "{role}" LOGIN PASSWORD \'{password_sql}\'')
            elif created:
                raise RuntimeError("Role exists without its runtime secret; reconcile credentials manually")
            await connection.execute(f'GRANT "{role}" TO "{admin["username"]}"')
            if not await connection.fetchval("SELECT 1 FROM pg_database WHERE datname=$1", database):
                await connection.execute(f'CREATE DATABASE "{database}" OWNER "{role}"')
            elif database == "app":
                await connection.execute(f'ALTER DATABASE "{database}" OWNER TO "{role}"')
            app_db = await asyncpg.connect(host=host, user=admin["username"], password=admin["password"], database=database, ssl="require", timeout=30)
            try:
                await app_db.execute(f'ALTER SCHEMA public OWNER TO "{role}"')
                await app_db.execute(f'GRANT USAGE, CREATE ON SCHEMA public TO "{role}"')
            finally:
                await app_db.close()
            if created:
                sm.put_secret_value(SecretId=arn, SecretString=json.dumps(credentials))
        cache, created = read_or_create(sm, os.environ["CACHE_SECRET"], lambda: {"password": secrets.token_urlsafe(36)})
        cache["url"] = f'redis://:{quote(cache["password"], safe="")}@{os.environ["PLATFORM_CACHE_HOST"]}:6379/0'
        if created:
            sm.put_secret_value(SecretId=os.environ["CACHE_SECRET"], SecretString=json.dumps(cache))
    finally:
        await connection.close()
    print("Fresh database roles, logical databases and runtime secrets are initialized.")


if __name__ == "__main__":
    asyncio.run(asyncio.wait_for(initialize(), timeout=300))
