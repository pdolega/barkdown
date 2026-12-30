const API = "https://api.github.com/repos/pdolega/shrike/releases/latest";

const NONE = { status: "No stable release yet", download: false };
// Only the page could not tell. `/download` asks GitHub another way, and may well find the release.
const UNAVAILABLE = { status: "Release data unavailable", download: true };

// What to offer, from GitHub's answer about the latest release. That one is
// never a draft or a pre-release; without any, GitHub answers 404.
export function offer(status, release) {
  if (status === 404) return NONE;
  if (status !== 200 || !release) return UNAVAILABLE;
  const version = release.tag_name?.match(/^v(\d+\.\d+\.\d+)$/)?.[1];
  // One that is still on its way to GitHub, or never got there whole, is listed too.
  const asset = (name) => release.assets.find((it) => it.name === name && it.state === "uploaded" && it.size > 0)?.browser_download_url;
  // `/download` makes its address from this tag and this name, so without them it finds nothing either.
  if (!version || !asset(`Shrike-${version}.zip`)) return { ...UNAVAILABLE, download: false };
  return {
    version,
    date: new Date(release.published_at).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" }),
    notes: release.html_url,
    checksum: asset(`Shrike-${version}.zip.sha256`),
  };
}

// Asked by the visitor's browser, not by a Function: GitHub allows 60 questions
// an hour for each address, and Cloudflare's are shared with everyone.
export async function latest() {
  try {
    const answer = await fetch(API, { credentials: "omit", referrerPolicy: "no-referrer", signal: AbortSignal.timeout(6000) });
    return offer(answer.status, answer.ok ? await answer.json() : null);
  } catch {
    return UNAVAILABLE;
  }
}
