# syntax=docker/dockerfile:1
# slop-hello: static hello world, served by nginx.
#   docker build -t slop-hello .
#   docker run --rm -p 8080:8080 slop-hello
#
# Deliberately no build step: the page in web/ is copied straight into the
# image, so there is nothing to compile and nothing to audit beyond the static
# files themselves.
#
# Base image is nginxinc/nginx-unprivileged (chroma-rush's shape, and the
# estate's shape for static hosts): it starts as the non-root nginx user
# (UID 101) and listens on 8080, so it needs no privileged port and no
# setuid dance. See nginx.conf.

FROM docker.io/nginxinc/nginx-unprivileged:1.27-alpine

LABEL org.opencontainers.image.title="slop-hello" \
      org.opencontainers.image.description="Static hello world page served by unprivileged nginx on port 8080" \
      org.opencontainers.image.source="https://github.com/initialed85/slop-hello"

# Replace the image's default site with ours (listen 8080 + /healthz).
COPY nginx.conf /etc/nginx/conf.d/default.conf

# The site itself: a single static file, no dependencies.
COPY web/ /usr/share/nginx/html/

EXPOSE 8080

# The base image already runs as nginx (UID 101); say so explicitly so the
# guarantee is visible in the image metadata rather than implied.
USER 101

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1