import assert from "node:assert/strict";
import { test } from "node:test";
import { onRequest } from "../functions/download.js";

const RELEASES = "https://github.com/pdolega/shrike/releases";

async function sentTo(t, github, query = "") {
  t.mock.method(globalThis, "fetch", github);
  const answer = await onRequest({ request: new Request(`https://shrike.md/download${query}`) });
  assert.equal(answer.status, 302);
  assert.equal(answer.headers.get("Set-Cookie"), null);
  assert.equal(answer.headers.get("Cache-Control"), "no-store");
  return answer.headers.get("Location");
}

// GitHub, whose latest release is at `to`, and has its zip or not.
const redirect = (to, zip = 302) => async (url, { method, redirect }) => {
  assert.equal(method, "HEAD");
  assert.equal(redirect, "manual");
  if (url === to.replace("/tag/", "/download/") + `/Shrike-${to.split("/v").at(-1)}.zip`) return new Response(null, { status: zip });
  assert.equal(url, `${RELEASES}/latest`);
  return new Response(null, { status: 302, headers: { Location: to } });
};

test("the latest release gives its zip", async (t) => {
  assert.equal(await sentTo(t, redirect(`${RELEASES}/tag/v0.3.0`)), `${RELEASES}/download/v0.3.0/Shrike-0.3.0.zip`);
});

test("a release whose zip is not there yet gives its page", async (t) => {
  assert.equal(await sentTo(t, redirect(`${RELEASES}/tag/v0.3.0`, 404)), `${RELEASES}/latest`);
});

test("the version that the page shows is the one that comes, without asking GitHub", async (t) => {
  const github = async () => assert.fail("asked");
  assert.equal(await sentTo(t, github, "?version=0.3.0"), `${RELEASES}/download/v0.3.0/Shrike-0.3.0.zip`);
});

test("anything else in place of a version gives the latest", async (t) => {
  for (const version of ["", "latest", "0.3.0/../../x", "https://example.com"]) {
    const to = await sentTo(t, redirect(`${RELEASES}/tag/v0.4.0`), `?version=${encodeURIComponent(version)}`);
    assert.equal(to, `${RELEASES}/download/v0.4.0/Shrike-0.4.0.zip`);
  }
});

test("without a release it goes to the releases on GitHub", async (t) => {
  assert.equal(await sentTo(t, redirect(RELEASES)), `${RELEASES}/latest`);
  assert.equal(await sentTo(t, async () => new Response(null, { status: 404 })), `${RELEASES}/latest`);
});

test("when GitHub does not answer it goes there all the same", async (t) => {
  assert.equal(await sentTo(t, async () => { throw new Error("timeout"); }), `${RELEASES}/latest`);
});
