import { latest } from "./release.js";

const at = (id) => document.getElementById(id);

// The preview starts as the page does, and follows the system when that changes.
const night = matchMedia("(prefers-color-scheme: dark)");
const follow = () => { at(night.matches ? "dark" : "light").checked = true; };
night.addEventListener("change", follow);
follow();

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
  at("get").classList.add("elsewhere");
  at("status").textContent = release.status;
  at("label").textContent = release.label;
  at("button").href = release.href;
}
