// Static SPA server for a client website built elsewhere (Vite/React dist/), shaped to the web-client image
// contract (templates/web-client/docker-compose.yml): port 3000, GET /api/health -> 200, uid 1001, read-only rootfs.
// No dependencies. Unknown paths without a file extension fall back to index.html (client-side routing).
import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { createServer } from "node:http";
import { extname, join, normalize, sep } from "node:path";

const ROOT = "/app/dist";
const PORT = Number(process.env.PORT || 3000);
// ASSET_REDIRECTS="/uploads/=https://cms.example.com/uploads/;..." : paths the site expects on its own host but that
// live on another host (e.g. CMS uploads when the SPA and its API share a host in production). 302, query kept.
const REDIRECTS = String(process.env.ASSET_REDIRECTS || "")
  .split(";")
  .map((r) => r.split("="))
  .filter(([from, to]) => from && from.startsWith("/") && /^https:\/\/[^/]+\//.test(to || ""))
  .map(([from, to]) => [from, to]);
const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8", ".json": "application/json", ".svg": "image/svg+xml", ".png": "image/png",
  ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".gif": "image/gif", ".ico": "image/x-icon",
  ".woff": "font/woff", ".woff2": "font/woff2", ".ttf": "font/ttf", ".txt": "text/plain; charset=utf-8",
  ".xml": "application/xml", ".webmanifest": "application/manifest+json", ".mp4": "video/mp4",
};

async function fileAt(path) {
  try {
    const s = await stat(path);
    return s.isFile() ? s : null;
  } catch {
    return null;
  }
}

createServer(async (req, res) => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405, { Allow: "GET, HEAD" }).end();
    return;
  }
  let pathname;
  try {
    pathname = decodeURIComponent(new URL(req.url, "http://x").pathname);
  } catch {
    res.writeHead(400).end();
    return;
  }
  if (pathname === "/api/health") {
    res.writeHead(200, { "Content-Type": "application/json", "Cache-Control": "no-store" }).end('{"status":"ok"}');
    return;
  }
  for (const [from, to] of REDIRECTS) {
    if (pathname.startsWith(from)) {
      const rest = new URL(req.url, "http://x");
      res.writeHead(302, { Location: to + rest.pathname.slice(from.length) + rest.search, "Cache-Control": "no-cache" }).end();
      return;
    }
  }
  let path = normalize(join(ROOT, pathname));
  if (path !== ROOT && !path.startsWith(ROOT + sep)) {
    res.writeHead(400).end();
    return;
  }
  let s = await fileAt(path);
  if (!s && pathname.endsWith("/")) s = await fileAt((path = join(path, "index.html")));
  if (!s) {
    if (extname(pathname)) {
      res.writeHead(404, { "Content-Type": "text/plain" }).end("Not found");
      return;
    }
    s = await fileAt((path = join(ROOT, "index.html")));
  }
  const hashed = pathname.startsWith("/assets/");
  res.writeHead(200, {
    "Content-Type": TYPES[extname(path).toLowerCase()] || "application/octet-stream",
    "Content-Length": s.size,
    "Cache-Control": hashed ? "public, max-age=31536000, immutable" : "no-cache",
    "X-Content-Type-Options": "nosniff",
  });
  if (req.method === "HEAD") res.end();
  else createReadStream(path).pipe(res);
}).listen(PORT, "0.0.0.0");
