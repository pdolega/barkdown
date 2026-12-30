const REPO = "https://github.com/pdolega/shrike";
const API = "https://api.github.com/repos/pdolega/shrike/releases/latest";

const NONE = { status: "No stable release yet", label: "Follow on GitHub", href: REPO };
const UNAVAILABLE = { status: "Release data unavailable", label: "Latest on GitHub", href: `${REPO}/releases/latest` };

// What to offer, from GitHub's answer about the latest release. That one is
// never a draft or a pre-release; without any, GitHub answers 404.
export function offer(status, release) {
  if (status === 404) return NONE;
  if (status !== 200) return UNAVAILABLE;
  const assets = release?.assets ?? [];
  const zip = assets.find(({ name }) => /^Shrike-.+\.zip$/.test(name));
  // `/download` counts on this name.
  if (!zip || release.tag_name !== `v${zip.name.slice("Shrike-".length, -".zip".length)}`) return UNAVAILABLE;
  return {
    version: release.tag_name,
    date: new Date(release.published_at).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" }),
    notes: release.html_url,
    checksum: assets.find(({ name }) => name === `${zip.name}.sha256`)?.browser_download_url,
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
