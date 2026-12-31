// Draws og.png, favicon.ico and apple-touch-icon.png into public/, with the Chrome installed on this Mac.
import { execFile } from "node:child_process";
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const here = fileURLToPath(new URL(".", import.meta.url));
const site = join(here, "../public");
const types = { html: "text/html", css: "text/css", svg: "image/svg+xml", webp: "image/webp", woff2: "font/woff2" };

const missing = [];
const server = createServer(({ url }, answer) => {
  const { pathname } = new URL(url, "http://localhost");
  try {
    const file = readFileSync(join(/^\/(og|icons)\.html$/.test(pathname) ? here : site, pathname));
    answer.writeHead(200, { "Content-Type": types[pathname.split(".").pop()] }).end(file);
  } catch {
    missing.push(pathname);
    answer.writeHead(404).end();
  }
});
await new Promise((done) => server.listen(0, "127.0.0.1", done));

const profile = mkdtempSync(join(tmpdir(), "shrike-pictures-"));
const chrome = (page, ...options) => promisify(execFile)(
  process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  ["--headless=new", `--user-data-dir=${profile}`, "--hide-scrollbars", "--force-device-scale-factor=1", "--virtual-time-budget=5000", ...options, `http://127.0.0.1:${server.address().port}/${page}`],
  { maxBuffer: 2 ** 24, timeout: 60_000 },
);

try {
  const card = join(profile, "og.png");
  await chrome("og.html", "--window-size=1200,630", `--screenshot=${card}`);

  const { stdout } = await chrome("icons.html", "--dump-dom");
  const icons = [...stdout.matchAll(/(\d+) data:image\/png;base64,([\w+/=]+)/g)].map(([, size, data]) => ({ size: +size, png: Buffer.from(data, "base64") }));
  if (missing.length) throw new Error(`Drawn without ${missing.join(", ")}`);
  if (icons.length !== 4) throw new Error("The icons were not drawn");
  copyFileSync(card, join(site, "og.png"));
  writeFileSync(join(site, "apple-touch-icon.png"), icons.pop().png);

  // An .ico is a list of where each picture is, and then the pictures.
  const list = Buffer.alloc(6 + 16 * icons.length);
  list.writeUInt16LE(1, 2);
  list.writeUInt16LE(icons.length, 4);
  let place = list.length;
  icons.forEach(({ size, png }, n) => {
    const entry = 6 + 16 * n;
    list.writeUInt8(size, entry);
    list.writeUInt8(size, entry + 1);
    list.writeUInt16LE(1, entry + 4);
    list.writeUInt16LE(32, entry + 6);
    list.writeUInt32LE(png.length, entry + 8);
    list.writeUInt32LE(place, entry + 12);
    place += png.length;
  });
  writeFileSync(join(site, "favicon.ico"), Buffer.concat([list, ...icons.map(({ png }) => png)]));
} finally {
  server.close();
  rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
}
