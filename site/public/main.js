import { film } from "./film.js";
import { latest } from "./release.js";

const at = (id) => document.getElementById(id);

// The page has the system's colours, and follows them, until the visitor chooses.
const night = matchMedia("(prefers-color-scheme: dark)");
let chosen = false;
const follow = () => { if (!chosen) at(night.matches ? "dark" : "light").checked = true; };
follow();

const update = film(at("film"), at("pause"), () => at("dark").checked ? "dark" : "light");
const repaint = () => {
  update();
  // The browser's own bar around the page.
  for (const meta of document.querySelectorAll("meta[name=theme-color]")) meta.content = getComputedStyle(document.body).backgroundColor;
};
for (const name of ["light", "dark"]) at(name).addEventListener("change", () => { chosen = true; repaint(); });
night.addEventListener("change", () => { follow(); repaint(); });

const release = await latest();
if (release.version) {
  at("version").textContent = `v${release.version} · `;
  // The very one that is shown, also when a newer one comes out meanwhile.
  at("button").href = `/download?version=${release.version}`;
  at("date").textContent = ` · ${release.date}`;
  at("notes").href = release.notes;
  if (release.checksum) {
    at("sha").href = release.checksum;
    at("checksum").hidden = false;
  }
} else {
  at("status").textContent = release.status;
  if (!release.download) {
    // A link that leads nowhere: still there and still read out, but not to be clicked.
    at("button").removeAttribute("href");
    at("button").setAttribute("role", "link");
    at("button").setAttribute("aria-disabled", "true");
    at("links").hidden = true;
  }
}
