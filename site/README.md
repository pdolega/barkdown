# shrike.md

The website of Shrike: plain files in `public/`, and one [Pages Function](https://developers.cloudflare.com/pages/functions/) for the download. Nothing is built or installed.

| | |
|---|---|
| `public/` | What is served. `_headers` has the security policy |
| `public/release.js` | What the page offers, from GitHub's answer about the latest release |
| `public/film.js` | Runs the film: which one, and when |
| `public/ink.webp` | Musashi's painting without its paper: only how dark the ink is, as transparency. The page fills it with its own ink colour, light or dark. Made from [Kobokumeigekizu.jpg](https://commons.wikimedia.org/wiki/File:Kobokumeigekizu.jpg) on Wikimedia Commons, marked there as public domain, with no credit required |
| `public/og.png` | The picture that Slack and others show with a link to the page |
| `public/favicon.ico`, `public/apple-touch-icon.png` | `icon.svg` as pixels, for those who take no SVG |
| `pictures/` | What those three are drawn from |
| `functions/download.js` | `/download`: sends the click to `Shrike-<version>.zip`, of the version that the page shows or else of the latest release. To GitHub's page for that one while its zip is not there |
| `test/` | `node --test` in this folder runs them (Node 22.7 or newer) |

To see it as Cloudflare serves it, in this folder:

```sh
npx wrangler pages dev public
```

## The download button

It needs no edit for a release. It goes by the names that the release job gives: the tag `v<version>`, `Shrike-<version>.zip` and `Shrike-<version>.zip.sha256`.

| GitHub says | The page shows |
|---|---|
| a release with its zip | **Download for macOS**, version, date, release notes, SHA-256 |
| no release (404) | "No stable release yet"; the button is muted and leads nowhere |
| a release without its zip | "Release data unavailable"; the button is muted too |
| anything else, or nothing | "Release data unavailable"; the button works, as `/download` finds the release by itself |

A private repository answers 404 to everyone, so its releases do not show, and its links lead visitors nowhere. **The repository has to be public before the site is.**

## The film

Shrike at work, 17 seconds in a loop, without sound. It fades from bare paper and back to it, within the first and the last half second. Its paper is the page's, so it has no frame. There are two, `film-light.mp4` and `film-dark.mp4`, equally long and in step, and a still picture of each (`.png`).

- A visitor gets only the one in the colours in use, once it is in view. Out of view it stops.
- A click on it, or Space or Enter, stops it and starts it again.
- The still picture shows instead to those who ask their system for less motion, who have no JavaScript, or whose phone refuses to start a film by itself.

To change it, replace all four files (H.264, 1920 × 1080, at most 25 MiB for Cloudflare). The window in it has to stay where it is, as the page lines up with it. Browsers keep the old ones for up to a day.

## The picture of a link, and the icons

`og.png` has the title, the lead and the painting of the page, in its light colours. The words come from `index.html`; `og:image:alt` there repeats the title. After a change to any of these or to `icon.svg`, draw all three files again, on a Mac with Chrome:

```sh
node pictures/draw.mjs
```

Slack keeps what it found at a link for a while, so an old picture there does not mean that the new one is not online. An address it has not seen, like `https://shrike.md/?2`, shows the new one.

## Set up Cloudflare, once

The zone `shrike.md` is on Cloudflare already, with **SSL/TLS → Full (strict)** and **Always Use HTTPS**.

1. **Workers & Pages → Create application → Continue to Pages** (at the bottom; the rest of that page makes Workers) **→ Import an existing Git repository**, pick `pdolega/shrike`:

   | | |
   |---|---|
   | Production branch | `main` |
   | Framework preset | None |
   | Build command | empty |
   | Build output directory | `public` |
   | Root directory (advanced) | `site` |

   The output directory is inside the root directory, so together they are `site/public`.
2. **Settings → Build → Build watch paths**: include `site/*` in place of `*`. Other commits then deploy nothing, except in a push that is empty or has at least 20 commits or 3000 changed files, which Cloudflare always builds.
3. **Metrics → Web Analytics → Enable**. Cloudflare adds its script with the next deployment, so run **Retry deployment** on the latest one. No token goes into this repository.
4. **Custom domains → Set up a custom domain**: `shrike.md`. Cloudflare makes the DNS record.
5. `www.shrike.md` goes to `shrike.md` ([Cloudflare's guide](https://developers.cloudflare.com/pages/how-to/www-redirect/)). Do not add it to the Pages project.
   - In the zone, **DNS → Add record**: `A`, `www`, `192.0.2.1`, Proxied.
   - In the account, **Bulk Redirects**: a list with `www.shrike.md` → `https://shrike.md`, 301, with *Preserve query string*, *Subpath matching* and *Preserve path suffix*. Then a rule that uses the list.

Afterwards each push to `main` that changes `site/` goes live. Other branches get a preview address.

## What is counted

Without cookies, storage in the browser or a consent banner:

- **Page views:** Web Analytics of the Pages project.
- **Clicks on Download:** **Functions Metrics** of the project. `/download` is its only Function, so requests are about the clicks, with those of a few bots. A second Function would mix the numbers.
- **Finished downloads:** GitHub's `download_count`:
  `gh api repos/pdolega/shrike/releases --jq '.[].assets[] | "\(.name) \(.download_count)"'`

The visitor's browser asks `api.github.com` about the release, without cookies or a referrer. GitHub sees the address it comes from, as it does for the download itself.

The fonts are those of the app, with their licences beside them. IBM Plex Mono is only packed as WOFF2, as its licence reserves the name for unchanged files; Literata is also cut down to Latin.
