// The film of Shrike at work: silent, in a loop, in the colours of the page. A
// still picture stands in its place until it runs, and whenever it cannot.
export function film(place, button, theme) {
  const calm = matchMedia("(prefers-reduced-motion: reduce)");
  const films = {};
  let wanted = !calm.matches, inView = false, last;

  // Only the film of the colours in use is fetched, and only once it is in view.
  const load = (name) => {
    const film = document.createElement("video");
    Object.assign(film, { src: `/film-${name}.mp4`, className: name, muted: true, loop: true, playsInline: true, ariaHidden: "true" });
    film.addEventListener("error", () => giveUp(name));
    place.append(film);
    return film;
  };

  // The still picture comes back, and the button offers to try again.
  const giveUp = (name) => {
    films[name]?.remove();
    delete films[name];
    wanted = false;
    update();
  };

  const update = () => {
    const name = theme(), running = wanted && inView;
    if (running) films[name] ??= load(name);
    for (const other of Object.values(films)) if (other !== films[name]) other.pause();
    const film = films[name];
    if (film) {
      // The other colours go on from the same moment.
      if (last && last !== film) film.currentTime = last.currentTime;
      last = film;
      // A phone that saves power refuses to start a film without a tap.
      if (running) film.play().catch((error) => { if (error.name === "NotAllowedError") giveUp(name); });
      else film.pause();
    }
    place.classList.toggle("paused", !wanted);
    button.setAttribute("aria-label", wanted ? "Pause the film" : "Play the film");
  };

  button.hidden = false;
  button.addEventListener("click", () => { wanted = !wanted; update(); });
  calm.addEventListener("change", () => { wanted = !calm.matches; update(); });
  new IntersectionObserver((entries) => { inView = entries.at(-1).isIntersecting; update(); }).observe(place);
  update();
  return update;
}
