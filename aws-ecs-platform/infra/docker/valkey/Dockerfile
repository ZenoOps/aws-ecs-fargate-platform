FROM valkey/valkey:8.1.3-bookworm@sha256:fea8b3e67b15729d4bb70589eb03367bab9ad1ee89c876f54327fc7c6e618571
USER root
RUN apt-get update && apt-get install -y --no-install-recommends util-linux && rm -rf /var/lib/apt/lists/*
COPY entrypoint.sh /usr/local/bin/platform-valkey
RUN chmod 0755 /usr/local/bin/platform-valkey
USER 999:999
ENTRYPOINT ["/usr/local/bin/platform-valkey"]
