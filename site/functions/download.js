// Sends a click on "Download" to the zip of the latest release on GitHub. It
// keeps and sets nothing. It is the only Function, so the request count of the
// project's Functions is the number of clicks.
const RELEASES = "https://github.com/pdolega/shrike/releases";

export async function onRequest() {
  // Where to go when the release cannot be told: GitHub's own page for it.
  let to = `${RELEASES}/latest`;
  try {
    // That page redirects to the latest tag. Unlike GitHub's API it has no small
    // hourly limit, which here would be shared with other sites on Cloudflare.
    const page = await fetch(to, { method: "HEAD", redirect: "manual", signal: AbortSignal.timeout(4000) });
    const tag = page.headers.get("Location")?.match(/\/releases\/tag\/(v[^/?#]+)$/)?.[1];
    if (tag) to = `${RELEASES}/download/${tag}/Shrike-${tag.slice(1)}.zip`;
  } catch {}
  return new Response(null, { status: 302, headers: { Location: to, "Cache-Control": "no-store" } });
}
