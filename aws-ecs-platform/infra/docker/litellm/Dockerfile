FROM ghcr.io/berriai/litellm:v1.80.5-stable@sha256:e9711f484c7c8462c028803130afef546aa54c8d2fc11120242c01bbadc12e65
COPY --from=litellm-config config.yaml /app/config.yaml
COPY litellm_migrate.py /opt/platform/litellm_migrate.py
