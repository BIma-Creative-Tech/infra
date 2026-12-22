# Static SPA website image (web-client contract: :3000, /api/health, uid 1001, read-only rootfs).
#   docker build -f templates/web-static-spa/Dockerfile -t web-<slug>:<sha12>-stg <context with dist/ + server.mjs>
# The SPA is built outside (client repo, node container) and copied in as dist/.
# --build-arg ASSET_REDIRECTS="/uploads/=https://<cms-host>/uploads/" for files served by another host (see server.mjs).
FROM node:20-alpine@sha256:fb4cd12c85ee03686f6af5362a0b0d56d50c58a04632e6c0fb8363f609372293
ARG ASSET_REDIRECTS=""
ENV ASSET_REDIRECTS=$ASSET_REDIRECTS
WORKDIR /app
COPY server.mjs /app/server.mjs
COPY dist /app/dist
USER 1001:1001
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD ["node", "-e", "fetch('http://127.0.0.1:3000/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
CMD ["node", "/app/server.mjs"]
