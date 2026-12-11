# ARTEX-ADB-Integration — host-side REA + ADB MCP server, exposed to ARTEX as a remote MCP endpoint.
#
# AUTHORIZED TESTING ONLY. Use this only against Android devices you own or are
# explicitly authorized in writing to test. See README.md.
#
# Build context is the repository ROOT:
#   docker build -f docker/Dockerfile -t artex-rea-adb:local .
# or just use docker-compose.rea-adb.yml.

FROM node:24-bookworm-slim

ARG REA_VERSION=6.8.0
ARG SUPERGATEWAY_VERSION=4.4.0

ENV ANDROID_SDK_ROOT=/opt/android/sdk \
    PATH=/opt/android/sdk/platform-tools:/opt/android/sdk/cmdline-tools/bin:/usr/local/bin:/usr/bin:/bin \
    REA_CACHE=/data/.rea-cache \
    TMPDIR=/data/.rea-tmp \
    MCP_PORT=8750

# JRE is for REA's bundled JADX (APK static analysis). curl/unzip/python3 are for the SDK fetcher.
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl unzip xz-utils python3 default-jre-headless \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/rea
COPY docker/package.json ./package.json
RUN npm install --omit=dev --no-audit --no-fund --ignore-scripts

# --- automated SDK download (platform-tools by default) at build time ---
COPY config/toolsets.json /opt/rea/config/toolsets.json
COPY scripts/fetch-sdk.sh /opt/rea/scripts/fetch-sdk.sh
RUN chmod +x /opt/rea/scripts/fetch-sdk.sh \
    && INSTALL_DIR=/opt/android/sdk CACHE_DIR=/tmp/sdk-cache \
       /opt/rea/scripts/fetch-sdk.sh --manifest /opt/rea/config/toolsets.json \
    && rm -rf /tmp/sdk-cache

# supergateway wraps REA's stdio MCP as a Streamable-HTTP + SSE endpoint.
# SSE endpoint:            http://<host>:8750/sse
# Streamable-HTTP endpoint: http://<host>:8750/mcp
EXPOSE 8750
CMD ["sh","-c","node /opt/rea/node_modules/.bin/supergateway \
  --stdio 'node /opt/rea/node_modules/.bin/rea mcp' \
  --port ${MCP_PORT} --host 0.0.0.0 \
  --outputTransport sse --ssePath /sse --messagePath /message"]
