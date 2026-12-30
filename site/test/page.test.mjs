import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";

let pages = 0;

// Runs the page's script on stand-ins for the elements it looks up.
async function open(t, answer, { dark = false, film = "" } = {}) {
  const elements = {};
  const element = () => ({
    hidden: true, checked: false, dataset: { film }, on: {}, attributes: { href: "/download" },
    setAttribute(name, value) { this.attributes[name] = value; },
    removeAttribute(name) { delete this.attributes[name]; },
    addEventListener(name, run) { this.on[name] = run; },
    replaceChildren(...children) { this.children = children; },
  });
  t.mock.method(globalThis, "fetch", async () => answer);
  const night = { matches: dark, addEventListener(name, run) { this[name] = run; } };
  globalThis.matchMedia = () => night;
  elements.night = night;
  globalThis.document = {
    createElement: (name) => ({ name, focus() { this.focused = true; }, pause() { this.pauses = (this.pauses ?? 0) + 1; } }),
    getElementById(id) {
      return elements[id] ??= element();
    },
  };
  await import(`../public/main.js?${++pages}`);
  return elements;
}

test("a release is shown, and the button gives that same version", async (t) => {
  const at = "https://github.com/pdolega/shrike/releases";
  const page = await open(t, Response.json({
    tag_name: "v0.3.0",
    html_url: `${at}/tag/v0.3.0`,
    published_at: "2027-01-04T10:00:00Z",
    assets: ["Shrike-0.3.0.zip", "Shrike-0.3.0.zip.sha256"].map((name) => ({ name, browser_download_url: `${at}/download/v0.3.0/${name}` })),
  }));
  assert.equal(page.version.textContent, "v0.3.0 · ");
  assert.equal(page.date.textContent, " · 4 Jan 2027");
  assert.equal(page.button.href, "/download?version=0.3.0");
  assert.equal(page.notes.href, `${at}/tag/v0.3.0`);
  assert.equal(page.sha.href, `${at}/download/v0.3.0/Shrike-0.3.0.zip.sha256`);
  assert.equal(page.checksum.hidden, false);
  assert.equal(page.light.checked, true);
});

test("without a release the button stays, but leads nowhere, and the page says why", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }), { dark: true });
  assert.equal(page.status.textContent, "No stable release yet");
  assert.deepEqual(page.button.attributes, { role: "link", "aria-disabled": "true" });
  assert.equal(page.links.hidden, true);
  assert.equal(page.dark.checked, true);
});

test("when GitHub does not tell, the button still downloads", async (t) => {
  const page = await open(t, new Response("{}", { status: 403 }));
  assert.equal(page.status.textContent, "Release data unavailable");
  assert.deepEqual(page.button?.attributes ?? { href: "/download" }, { href: "/download" });
  assert.equal(page.links, undefined);
});

test("the preview follows the system, but not away from the film", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }));
  page.night.matches = true;
  page.night.change();
  assert.equal(page.dark.checked, true);
  page.night.matches = false;
  page.light.checked = false;
  page.night.change();
  assert.equal(page.light.checked, true);
  page.night.matches = true;
  Object.assign(page.showing, { checked: true });
  page.dark.checked = false;
  page.night.change();
  assert.equal(page.dark.checked, false);
});

test("without a film the page does not offer one", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }));
  assert.notEqual(page.filming?.hidden, false);
  assert.notEqual(page.film?.hidden, false);
  assert.equal(page.light.checked, true);
});

test("the film loads on a click, and stops when the text is shown again", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }), { film: "/shrike.mp4" });
  assert.deepEqual([page.filming.hidden, page.film.hidden], [false, false]);
  assert.equal(page.light.checked, true);
  assert.equal(page.film?.children, undefined);
  page.play.on.click();
  const [film] = page.film.children;
  assert.deepEqual([film.name, film.src, film.controls, film.autoplay, film.focused], ["video", "/shrike.mp4", true, true, true]);
  page.light.on.change();
  assert.equal(film.pauses, 1);
  page.dark.on.change();
  assert.equal(film.pauses, 2);
});

const site = new URL("../public/", import.meta.url);
const html = readFileSync(new URL("index.html", site), "utf8");

test("the page has every element that its script and its style look up", () => {
  const script = readFileSync(new URL("main.js", site), "utf8");
  const ids = [...script.matchAll(/\bat\("(\w+)"\)/g), ...script.matchAll(/\? "(\w+)" : "(\w+)"\)/g)].flatMap(([, ...names]) => names);
  const css = readFileSync(new URL("style.css", site), "utf8");
  ids.push(...[...css.matchAll(/#([a-z]+)\b/g)].map(([, name]) => name));
  assert.ok(ids.includes("button") && ids.includes("dark") && ids.includes("showing"));
  for (const id of ids) assert.equal(html.split(`id="${id}"`).length, 2, id);
});

test("Film is offered only when its file is there", () => {
  const [, film] = html.match(/ data-film="([^"]*)"/);
  assert.match(html, /<label id="filming" hidden>/);
  assert.match(html, /<div class="film" id="film" hidden>/);
  if (film) assert.match(film, /^\/[\w.-]+\.mp4$/);
  if (film) assert.ok(existsSync(new URL(`.${film}`, site)), film);
});

test("every file that the page names is there", () => {
  const css = readFileSync(new URL("style.css", site), "utf8");
  const files = [...html.matchAll(/(?:href|src)="\/([\w./-]+)"/g), ...css.matchAll(/url\(\/([\w./-]+)\)/g)].map(([, name]) => name).filter((name) => name !== "download");
  assert.ok(files.includes("ink.webp"));
  for (const name of files) assert.ok(existsSync(new URL(name, site)), name);
});

test("nothing in the page needs what the security policy forbids", () => {
  assert.doesNotMatch(html, /<style|\sstyle=|<script(?![^>]*\ssrc=)|\son\w+=/);
});

test("without JavaScript the button downloads too", () => {
  assert.match(html, /<a class="button" id="button" href="\/download">/);
  assert.match(html, /<a class="source" href="https:\/\/github.com\/pdolega\/shrike">View on GitHub /);
});

test("the security policy lets in what the page needs, and nothing by default", () => {
  const policy = readFileSync(new URL("_headers", site), "utf8").match(/Content-Security-Policy: (.*)/)[1];
  const allowed = Object.fromEntries(policy.split("; ").map((part) => part.split(/ (.*)/)));
  assert.equal(allowed["default-src"], "'none'");
  for (const kind of ["style-src", "img-src", "font-src", "media-src"]) assert.equal(allowed[kind], "'self'", kind);
  // Cloudflare adds the script of Web Analytics, which reports to the second address.
  assert.equal(allowed["script-src"], "'self' https://static.cloudflareinsights.com");
  assert.equal(allowed["connect-src"], "'self' https://api.github.com https://cloudflareinsights.com");
});
