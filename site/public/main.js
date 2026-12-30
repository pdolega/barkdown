import { latest } from "./release.js";

const at = (id) => document.getElementById(id);

// The preview starts as the page does, and follows the system when that changes.
const night = matchMedia("(prefers-color-scheme: dark)");
const follow = () => { if (!at("showing").checked) at(night.matches ? "dark" : "light").checked = true; };
night.addEventListener("change", follow);
follow();

// The film is a third thing to show there, while `data-film` has its address.
const address = at("play").dataset.film;
if (address) {
  at("filming").hidden = at("film").hidden = false;
  at("play").addEventListener("click", () => {
    const film = document.createElement("video");
    Object.assign(film, { src: address, controls: true, autoplay: true, playsInline: true, ariaLabel: "Shrike in 27 seconds" });
    for (const other of [at("light"), at("dark")]) other.addEventListener("change", () => film.pause());
    at("film").replaceChildren(film);
    film.focus();
  });
}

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
