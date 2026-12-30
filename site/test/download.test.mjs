import assert from "node:assert/strict";
import { test } from "node:test";
import { onRequest } from "../functions/download.js";

const RELEASES = "https://github.com/pdolega/shrike/releases";

async function sentTo(t, github) {
  t.mock.method(globalThis, "fetch", github);
  const answer = await onRequest();
  assert.equal(answer.status, 302);
  assert.equal(answer.headers.get("Set-Cookie"), null);
  assert.equal(answer.headers.get("Cache-Control"), "no-store");
  return answer.headers.get("Location");
}

const redirect = (to) => async (url, { redirect }) => {
  assert.equal(url, `${RELEASES}/latest`);
  assert.equal(redirect, "manual");
  return new Response(null, { status: 302, headers: { Location: to } });
};

test("the latest release gives its zip", async (t) => {
  assert.equal(await sentTo(t, redirect(`${RELEASES}/tag/v0.3.0`)), `${RELEASES}/download/v0.3.0/Shrike-0.3.0.zip`);
});

test("without a release it goes to the releases on GitHub", async (t) => {
  assert.equal(await sentTo(t, redirect(RELEASES)), `${RELEASES}/latest`);
  assert.equal(await sentTo(t, async () => new Response(null, { status: 404 })), `${RELEASES}/latest`);
});

test("when GitHub does not answer it goes there all the same", async (t) => {
  assert.equal(await sentTo(t, async () => { throw new Error("timeout"); }), `${RELEASES}/latest`);
});
