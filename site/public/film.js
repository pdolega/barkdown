// The film of Shrike at work: silent, in a loop, in the colours of the page. A
// still picture stands in its place until it runs, and whenever it cannot.
export function film(place, button, theme) {
  const calm = matchMedia("(prefers-reduced-motion: reduce)");
  const films = {};
  // What the visitor clicked for: true, false, or nothing yet.
  let asked, inView = false, last;

  // Only the film of the colours in use is fetched, and only once it is in view.
  const load = (name) => {
    const film = document.createElement("video");
    Object.assign(film, { src: `/film-${name}.mp4`, className: name, muted: true, loop: true, playsInline: true, ariaHidden: "true" });
    film.addEventListener("error", () => giveUp(name, film));
    // Until then the still picture is what there is to see.
    film.addEventListener("loadeddata", () => film.classList.add("ready"));
    place.append(film);
    return film;
  };

  const drop = (name) => {
    films[name].remove();
    delete films[name];
  };

  // The still picture comes back, and the button offers to try again. When it is
  // the film of the other colours that fails, the one in view goes on.
  const giveUp = (name, film) => {
    if (films[name] !== film) return;
    drop(name);
    if (name === theme()) asked = false;
    update();
  };

  const update = () => {
    const name = theme(), wanted = asked ?? !calm.matches, running = wanted && inView;
    if (running) films[name] ??= load(name);
    for (const other of Object.values(films)) if (other !== films[name]) other.pause();
    const film = films[name];
    if (film) {
      // The other colours go on from the same moment. The first film skips its
      // fade from bare paper, or the still picture would vanish for a moment.
      if (last !== film) film.currentTime = last?.currentTime ?? 0.5;
      last = film;
      // A phone that saves power refuses to start a film without a tap.
      if (running) film.play().catch((error) => { if (error.name === "NotAllowedError") giveUp(name, film); });
      else film.pause();
    }
    place.classList.toggle("paused", !wanted);
    button.setAttribute("aria-label", wanted ? "Pause the film" : "Play the film");
  };

  button.hidden = false;
  button.addEventListener("click", () => { asked = !(asked ?? !calm.matches); update(); });
  // The film can be taller than what is left of the window, with the sign below it.
  button.addEventListener("focus", () => requestAnimationFrame(() => {
    if (button.matches(":focus-visible")) button.firstElementChild.scrollIntoView({ block: "nearest" });
  }));
  calm.addEventListener("change", () => {
    // A film that the visitor stopped stays so.
    if (asked) asked = undefined;
    if (calm.matches) Object.keys(films).forEach(drop);
    update();
  });
  new IntersectionObserver((entries) => { inView = entries.at(-1).isIntersecting; update(); }).observe(place);
  update();
  return update;
}
