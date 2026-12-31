import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { inflateSync } from "node:zlib";

let pages = 0;

// Runs the page's script on stand-ins for the elements it looks up. `refuse` is why a film does not start.
async function open(t, answer, { dark = false, calm = false, refuse, early } = {}) {
  const page = { films: [], refuse, ground: "rgb(1, 2, 3)", metas: [{}, {}] };
  const listener = () => ({ on: {}, addEventListener(name, run) { this.on[name] = run; } });
  const element = () => ({
    ...listener(), hidden: true, checked: false, classes: new Set(), attributes: { href: "/download" },
    setAttribute(name, value) { this.attributes[name] = value; },
    removeAttribute(name) { delete this.attributes[name]; },
    append(film) { page.films.push(film); },
    set href(to) { this.attributes.href = to; },
    get href() { return this.attributes.href; },
  });
  t.mock.method(globalThis, "fetch", async () => answer);
  page.night = { ...listener(), matches: dark };
  page.calm = { ...listener(), matches: calm };
  globalThis.matchMedia = (query) => query.includes("dark") ? page.night : page.calm;
  globalThis.getComputedStyle = () => ({ backgroundColor: page.ground });
  globalThis.IntersectionObserver = class {
    constructor(run) { page.view = (isIntersecting) => run([{ isIntersecting }]); }
    observe(place) { page.observed = place; }
  };
  globalThis.document = {
    body: {},
    querySelectorAll: () => page.metas,
    createElement: (kind) => ({
      ...listener(), kind, currentTime: 0, running: false, classes: [],
      classList: { add(name) { page.films.find((film) => film.classList === this).classes.push(name); } },
      setAttribute() {},
      async play() { if (page.refuse) throw Object.assign(new Error(), { name: page.refuse }); this.running = true; },
      pause() { this.running = false; },
      remove() { page.films.splice(page.films.indexOf(this), 1); },
    }),
    getElementById(id) {
      if (!page[id]) { const it = page[id] = element(); it.classList = { toggle: (name, on) => on ? it.classes.add(name) : it.classes.delete(name) }; }
      return page[id];
    },
  };
  page.choose = (name) => { for (const it of ["light", "dark"]) page[it].checked = it === name; page[name].on.click(); page[name].on.change(); };
  if (early) document.getElementById(early).checked = true;
  page.running = () => page.films.filter((film) => film.running).map((film) => film.src);
  await import(`../public/main.js?${++pages}`);
  return page;
}
const nothing = () => new Response("{}", { status: 404 });

test("a release is shown, and the button gives that same version", async (t) => {
  const at = "https://github.com/pdolega/shrike/releases";
  const page = await open(t, Response.json({
    tag_name: "v0.3.0",
    html_url: `${at}/tag/v0.3.0`,
    published_at: "2027-01-04T10:00:00Z",
    assets: ["Shrike-0.3.0.zip", "Shrike-0.3.0.zip.sha256"].map((name) => ({ name, state: "uploaded", size: 1, browser_download_url: `${at}/download/v0.3.0/${name}` })),
  }));
  assert.equal(page.version.textContent, "v0.3.0 · ");
  assert.equal(page.date.textContent, "· 4 Jan 2027");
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

test("the page follows the system's colours until the visitor chooses", async (t) => {
  const page = await open(t, nothing());
  assert.equal(page.light.checked, true);
  page.night.matches = true;
  page.night.on.change();
  assert.equal(page.dark.checked, true);
  assert.deepEqual(page.metas.map((meta) => meta.content), [page.ground, page.ground]);
  page.choose("light");
  page.dark.checked = false;
  page.night.on.change();
  assert.equal(page.dark.checked, false);
});

test("a choice counts also when it is of the colours already there, or made before the script runs", async (t) => {
  const page = await open(t, nothing());
  page.light.on.click();
  page.night.matches = true;
  page.night.on.change();
  assert.equal(page.dark.checked, false);
  const quick = await open(t, nothing(), { early: "dark" });
  assert.deepEqual([quick.light?.checked, quick.dark.checked, quick.metas[0].content], [false, true, quick.ground]);
});

test("the film runs only while it is in view, and none is fetched before", async (t) => {
  const page = await open(t, nothing());
  assert.equal(page.observed, page.film);
  assert.equal(page.films.length, 0);
  page.view(true);
  const [film] = page.films;
  assert.deepEqual([film.kind, film.className, film.muted, film.loop, film.playsInline, film.controls], ["video", "light", true, true, true, undefined]);
  // The still picture stays until there is something to see.
  assert.deepEqual(film.classes, []);
  film.on.loadeddata();
  assert.deepEqual(film.classes, ["ready"]);
  assert.equal(film.currentTime, 0.5);
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  page.view(false);
  assert.deepEqual(page.running(), []);
  page.view(true);
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  assert.equal(page.films.length, 1);
});

test("the other colours bring their own film, at the same moment", async (t) => {
  const page = await open(t, nothing(), { dark: true });
  page.view(true);
  assert.deepEqual(page.running(), ["/film-dark.mp4"]);
  page.films[0].currentTime = 7;
  page.choose("light");
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  assert.equal(page.films[1].currentTime, 7);
  assert.deepEqual(page.films.map((film) => film.className), ["dark", "light"]);
  // The one out of use fails late: the other goes on.
  page.films[0].on.error();
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  assert.equal(page.pause.attributes["aria-label"], "Pause the film");
});

test("a click stops the film, and it stays so in and out of view and in other colours", async (t) => {
  const page = await open(t, nothing());
  page.view(true);
  assert.equal(page.pause.hidden, false);
  assert.equal(page.pause.attributes["aria-label"], "Pause the film");
  page.pause.on.click();
  assert.equal(page.pause.attributes["aria-label"], "Play the film");
  assert.ok(page.film.classes.has("paused"));
  page.view(false);
  page.view(true);
  page.choose("dark");
  assert.deepEqual(page.running(), []);
  page.pause.on.click();
  assert.deepEqual(page.running(), ["/film-dark.mp4"]);
  assert.ok(!page.film.classes.has("paused"));
});

test("with less motion asked for, there is a still picture until a click", async (t) => {
  const page = await open(t, nothing(), { calm: true });
  page.view(true);
  assert.equal(page.films.length, 0);
  assert.equal(page.pause.attributes["aria-label"], "Play the film");
  page.pause.on.click();
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
});

test("less motion asked for meanwhile brings the still picture back, and undoes no pause", async (t) => {
  const page = await open(t, nothing());
  const ask = (matches) => { page.calm.matches = matches; page.calm.on.change(); };
  page.view(true);
  ask(true);
  assert.equal(page.films.length, 0);
  ask(false);
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  page.pause.on.click();
  ask(true);
  ask(false);
  assert.deepEqual(page.running(), []);
  assert.equal(page.pause.attributes["aria-label"], "Play the film");
});

test("a film that does not start leaves the still picture and an offer to play", async (t) => {
  const page = await open(t, nothing(), { refuse: "NotAllowedError" });
  page.view(true);
  await new Promise(setImmediate);
  assert.equal(page.films.length, 0);
  assert.equal(page.pause.attributes["aria-label"], "Play the film");
  page.refuse = undefined;
  page.pause.on.click();
  assert.deepEqual(page.running(), ["/film-light.mp4"]);
  page.films[0].on.error();
  assert.equal(page.films.length, 0);
});

test("a film stopped while it starts is not taken for one that cannot", async (t) => {
  const page = await open(t, nothing(), { refuse: "AbortError" });
  page.view(true);
  await new Promise(setImmediate);
  assert.equal(page.films.length, 1);
  assert.equal(page.pause.attributes["aria-label"], "Pause the film");
});

const site = new URL("../public/", import.meta.url);
const html = readFileSync(new URL("index.html", site), "utf8").replace(/<!--.*?-->/gs, "");

// How wide and high a PNG is, once all its parts and pixels are there.
function size(png) {
  assert.equal(png.toString("latin1", 0, 8), "\x89PNG\r\n\x1a\n");
  let [at, part] = [8, ""];
  const pixels = [];
  while (at < png.length) {
    part = png.toString("latin1", at + 4, at + 8);
    const next = at + 12 + png.readUInt32BE(at);
    if (part === "IDAT") pixels.push(png.subarray(at + 8, next - 4));
    at = next;
  }
  assert.deepEqual([part, at], ["IEND", png.length]);
  const [wide, high] = [png.readUInt32BE(16), png.readUInt32BE(20)];
  // Eight bits a colour, with transparency or without; each row has a byte before it.
  const deep = { 2: 3, 6: 4 }[png[25]];
  assert.equal(inflateSync(Buffer.concat(pixels)).length, high * (1 + wide * deep));
  return [wide, high];
}

test("the page has every element that its script and its style look up", () => {
  const script = readFileSync(new URL("main.js", site), "utf8");
  const ids = [...script.matchAll(/\bat\("(\w+)"\)/g), ...script.matchAll(/\? "(\w+)" : "(\w+)"\)/g)].flatMap(([, ...names]) => names);
  const css = readFileSync(new URL("style.css", site), "utf8");
  ids.push(...[...css.matchAll(/#([a-z]+)\b/g)].map(([, name]) => name));
  assert.ok(ids.includes("button") && ids.includes("dark") && ids.includes("pause"));
  for (const id of ids) assert.equal(html.split(`id="${id}"`).length, 2, id);
});

test("the focus is marked on the film's sign, never as a frame around the film", () => {
  const css = readFileSync(new URL("style.css", site), "utf8");
  assert.match(css, /\.film button:focus-visible \{ outline: 0; \}/);
  assert.match(css, /\.film button:focus-visible svg \{ outline: 2px solid/);
});

test("the reeds end the page without a caption, and no heading skips a level", () => {
  assert.match(html, /<div class="credit">\s*<div class="art" aria-hidden="true"><span class="brush"><\/span><\/div>\s*<\/div>\s*<\/main>/);
  assert.doesNotMatch(html, /Barren Tree|Musashi/);
  const levels = [...html.matchAll(/<h([1-6])\b/g)].map(([, level]) => +level);
  assert.equal(levels.filter((level) => level === 1).length, 1);
  levels.forEach((level, n) => assert.ok(level <= (levels[n - 1] ?? 0) + 1, levels.join()));

  // Room for them beside the long painting, and on narrow screens a picture of their own.
  const css = readFileSync(new URL("style.css", site), "utf8");
  const [wide, narrow] = css.split("@media (max-width: 1120px)");
  assert.match(wide, /\.credit \{ height: calc\([^;]*lh\); font: 16px\/1\.25 /);
  assert.match(narrow, /\.credit > \.art \{ display: block; \}/);
  assert.match(narrow, /\.credit \{ --wide: [^;]+; position: relative; height: calc\([^;]*var\(--wide\)\);/);
});

test("every file that the page names is there", () => {
  const css = readFileSync(new URL("style.css", site), "utf8");
  const files = [...html.matchAll(/(?:href|src)="\/([\w./-]+)"/g), ...css.matchAll(/url\(\/([\w./-]+)\)/g)].map(([, name]) => name).filter((name) => name !== "download");
  // The film's address is put together in its script.
  files.push("film-light.mp4", "film-dark.mp4");
  assert.ok(files.includes("ink.webp") && files.includes("film-light.png") && files.includes("film-dark.png"));
  for (const name of files) assert.ok(existsSync(new URL(name, site)), name);
});

test("a link to the page shows a picture, and says its true size", () => {
  const meta = Object.fromEntries([...html.matchAll(/<meta (?:property|name)="([\w:]+)" content="([^"]*)">/g)].map(([, name, content]) => [name, content]));
  // Who shows links wants the whole address.
  assert.equal(meta["og:image"], "https://shrike.md/og.png");
  assert.equal(meta["twitter:image"], meta["og:image"]);
  assert.equal(meta["twitter:card"], "summary_large_image");
  assert.equal(meta["og:image:type"], "image/png");
  // The picture has the page's title in it.
  const title = html.match(/<h1[^>]*>(.*?)<\/h1>/s)[1].replace(/<[^>]+>/g, "").replace(/\s+/g, " ").trim();
  assert.ok(meta["og:image:alt"].startsWith(title), title);
  // pictures/og.html looks for the lead by this name.
  assert.match(html, /<p class="lead">/);
  assert.deepEqual([meta["og:image:width"], meta["og:image:height"]].map(Number), [1200, 630]);
  assert.deepEqual(size(readFileSync(new URL("og.png", site))), [1200, 630]);
});

test("there is an icon for those who take no SVG", () => {
  assert.match(html, /<link rel="icon" href="\/favicon.ico" sizes="32x32">/);
  assert.match(html, /<link rel="apple-touch-icon" href="\/apple-touch-icon.png">/);
  assert.deepEqual(size(readFileSync(new URL("apple-touch-icon.png", site))), [180, 180]);
  const ico = readFileSync(new URL("favicon.ico", site));
  assert.deepEqual([ico.readUInt16LE(0), ico.readUInt16LE(2), ico.readUInt16LE(4)], [0, 1, 3]);
  [16, 32, 48].forEach((wide, n) => {
    const [length, place] = [ico.readUInt32LE(14 + 16 * n), ico.readUInt32LE(18 + 16 * n)];
    assert.deepEqual([...ico.subarray(6 + 16 * n, 8 + 16 * n)], [wide, wide]);
    assert.ok(place + length <= ico.length);
    assert.deepEqual(size(ico.subarray(place, place + length)), [wide, wide]);
  });
});

test("nothing in the page needs what the security policy forbids", () => {
  assert.doesNotMatch(html, /<style|\sstyle=|<script(?![^>]*\ssrc=)|\son\w+=/);
});

test("without JavaScript the button downloads too", () => {
  assert.match(html, /<\/svg>\s*Download for macOS\s*<\/a>\s*<a class="source"/);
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
