import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";

let pages = 0;

// Runs the page's script on stand-ins for the elements it looks up.
async function open(t, answer, { dark = false } = {}) {
  const elements = {};
  const element = () => ({
    hidden: true, checked: false, classes: [], dataset: {}, on: {},
    classList: { add(name) { this.of.classes.push(name); } },
    addEventListener(name, run) { this.on[name] = run; },
    replaceChildren(...children) { this.children = children; },
    focus() {},
  });
  t.mock.method(globalThis, "fetch", async () => answer);
  const night = { matches: dark, addEventListener(name, run) { this[name] = run; } };
  globalThis.matchMedia = () => night;
  elements.night = night;
  globalThis.document = {
    createElement: (name) => ({ name, focus() {}, pause() { this.paused = true; } }),
    getElementById(id) {
      if (!elements[id]) { elements[id] = element(); elements[id].classList.of = elements[id]; }
      return elements[id];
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

test("without a release the button leads to GitHub and says why", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }), { dark: true });
  assert.deepEqual(page.get.classes, ["elsewhere"]);
  assert.equal(page.status.textContent, "No stable release yet");
  assert.equal(page.label.textContent, "Follow on GitHub");
  assert.equal(page.button.href, "https://github.com/pdolega/shrike");
  assert.equal(page.dark.checked, true);
});

test("the preview follows the system, but not away from the film", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }));
  page.night.matches = true;
  page.night.change();
  assert.equal(page.dark.checked, true);
  Object.assign(page.showing, { checked: true });
  page.dark.checked = false;
  page.night.change();
  assert.equal(page.dark.checked, false);
});

test("without a film, a click on it says so", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }));
  assert.equal(page.filming.hidden, false);
  assert.equal(page.says?.textContent, undefined);
  page.play.dataset.film = "";
  page.play.on.click();
  assert.equal(page.says.textContent, "The film is coming soon");
  assert.equal(page.film?.children, undefined);
});

test("the film loads on a click, and stops when the text is shown again", async (t) => {
  const page = await open(t, new Response("{}", { status: 404 }));
  page.play.dataset.film = "/shrike.mp4";
  assert.equal(page.film?.children, undefined);
  page.play.on.click();
  const [film] = page.film.children;
  assert.deepEqual([film.name, film.src, film.controls], ["video", "/shrike.mp4", true]);
  page.light.on.change();
  assert.equal(film.paused, true);
});

const site = new URL("../public/", import.meta.url);
const html = readFileSync(new URL("index.html", site), "utf8");

test("the page has every element that its script looks up", () => {
  const script = readFileSync(new URL("main.js", site), "utf8");
  const ids = [...script.matchAll(/\bat\("(\w+)"\)/g), ...script.matchAll(/\? "(\w+)" : "(\w+)"\)/g)].flatMap(([, ...names]) => names);
  assert.ok(ids.includes("button") && ids.includes("dark"));
  for (const id of ids) assert.equal(html.split(`id="${id}"`).length, 2, id);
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
