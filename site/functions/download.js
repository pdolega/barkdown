// Sends a click on "Download" to the zip on GitHub: of the version that the page
// shows and asks for, or else of the latest release. It keeps and sets nothing.
// It is the only Function, so the request count of the project's Functions tells
// about how many clicks there were.
const RELEASES = "https://github.com/pdolega/shrike/releases";

const zip = (version) => `${RELEASES}/download/v${version}/Shrike-${version}.zip`;

export async function onRequest({ request }) {
  const asked = new URL(request.url).searchParams.get("version");
  return sendTo(/^\d+\.\d+\.\d+$/.test(asked) ? zip(asked) : await latest());
}

function sendTo(address) {
  return new Response(null, { status: 302, headers: { Location: address, "Cache-Control": "no-store" } });
}

async function latest() {
  // Where to go when the release cannot be told: GitHub's own page for it.
  const page = `${RELEASES}/latest`;
  try {
    // That page redirects to the latest tag. Unlike GitHub's API it has no small
    // hourly limit, which here would be shared with other sites on Cloudflare.
    const ask = { method: "HEAD", redirect: "manual", signal: AbortSignal.timeout(4000) };
    const answer = await fetch(page, ask);
    const version = answer.headers.get("Location")?.match(/\/releases\/tag\/v([^/?#]+)$/)?.[1];
    // A release is out some minutes before its zip is. GitHub redirects to a file that is there.
    return version && (await fetch(zip(version), ask)).status < 400 ? zip(version) : page;
  } catch {
    return page;
  }
}
