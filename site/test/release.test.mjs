import assert from "node:assert/strict";
import { test } from "node:test";
import { latest, offer } from "../public/release.js";

const file = (name) => ({ name, state: "uploaded", size: 1, browser_download_url: `https://github.com/pdolega/shrike/releases/download/v0.3.0/${name}` });
const release = (...names) => ({
  tag_name: "v0.3.0",
  html_url: "https://github.com/pdolega/shrike/releases/tag/v0.3.0",
  published_at: "2026-12-31T23:30:00Z",
  assets: names.map(file),
});

test("a release gives its version, date, notes and checksum", () => {
  assert.deepEqual(offer(200, release("Shrike-0.3.0-symbols.zip", "Shrike-0.3.0.zip.sha256", "Shrike-0.3.0.zip")), {
    version: "0.3.0",
    date: "31 Dec 2026",
    notes: "https://github.com/pdolega/shrike/releases/tag/v0.3.0",
    checksum: "https://github.com/pdolega/shrike/releases/download/v0.3.0/Shrike-0.3.0.zip.sha256",
  });
});

test("a release without a checksum is offered without one", () => {
  const { version, checksum } = offer(200, release("Shrike-0.3.0.zip"));
  assert.equal(version, "0.3.0");
  assert.equal(checksum, undefined);
});

test("no release yet leaves nothing to download", () => {
  assert.deepEqual(offer(404, null), { status: "No stable release yet", download: false });
});

test("a release without the zip that /download gives is not offered", () => {
  for (const names of [[], ["Shrike-0.3.0.zip.sha256"], ["Shrike-0.2.0.zip"], ["Barkdown-0.3.0.zip"]]) {
    assert.deepEqual(offer(200, release(...names)), { status: "Release data unavailable", download: false }, names.join());
  }
  for (const unfinished of [{ state: "starter" }, { size: 0 }]) {
    assert.equal(offer(200, { ...release(), assets: [{ ...file("Shrike-0.3.0.zip"), ...unfinished }] }).download, false);
  }
  assert.equal(offer(200, { ...release("Shrike-0.3.0.zip"), tag_name: "r0.3.0" }).status, "Release data unavailable");
});

test("the page asks GitHub about the latest release, and tells it nothing else", async (t) => {
  const github = t.mock.method(globalThis, "fetch", async () => Response.json(release("Shrike-0.3.0.zip")));
  assert.equal((await latest()).version, "0.3.0");
  const [address, options] = github.mock.calls[0].arguments;
  assert.equal(address, "https://api.github.com/repos/pdolega/shrike/releases/latest");
  assert.equal(options.credentials, "omit");
  assert.equal(options.referrerPolicy, "no-referrer");

  t.mock.method(globalThis, "fetch", async () => new Response("{}", { status: 404 }));
  assert.equal((await latest()).status, "No stable release yet");
});

test("a refusal, a broken answer and no network all leave the download to the server", async (t) => {
  const answers = [
    async () => new Response("{}", { status: 403 }),
    async () => new Response("{}", { status: 500 }),
    async () => new Response("<html>"),
    async () => new Response("null"),
    async () => { throw new TypeError("offline"); },
  ];
  for (const answer of answers) {
    t.mock.method(globalThis, "fetch", answer);
    assert.deepEqual(await latest(), { status: "Release data unavailable", download: true });
  }
});
