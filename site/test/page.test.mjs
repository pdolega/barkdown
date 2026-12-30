import assert from "node:assert/strict";
import { test } from "node:test";

let pages = 0;

// Runs the page's script on stand-ins for the elements it looks up.
async function open(t, answer, { dark = false } = {}) {
  const elements = {};
  const element = () => ({ hidden: true, classes: [], classList: { add(name) { this.of.classes.push(name); } } });
  t.mock.method(globalThis, "fetch", async () => answer);
  globalThis.matchMedia = () => ({ matches: dark, addEventListener() {} });
  globalThis.document = {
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
