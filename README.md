# slop-hello

A static "Hello, World" page and the Docker image that serves it. No backend, no
build step, no dependencies: `web/index.html` is copied into an unprivileged
nginx and served on port **8080**.

## Build

```bash
docker build -t slop-hello .
```

## Run

```bash
docker run --rm -p 8080:8080 slop-hello
```

Then:

```bash
curl -i localhost:8080/          # 200 + the page
curl -i localhost:8080/healthz   # 200 "ok" - the probe endpoint
```

## Layout

```
web/index.html   the page (inline CSS, no assets, no JS)
nginx.conf       the whole server config: listen 8080, /healthz, no caching
Dockerfile       nginxinc/nginx-unprivileged + the two files above
```

## Why unprivileged nginx on 8080

The image runs as the `nginx` user (UID 101), which cannot bind port 80, so it
listens on 8080 instead. That is the same shape as the other static hosts in the
estate (e.g. `chroma-rush`), and it means the container needs no privileged port,
no `NET_BIND_SERVICE` and no `runAsUser` juggling at deploy time.

## Not in this repo

CI (build + publish) and the Kubernetes manifests are separate tickets.