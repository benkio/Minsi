// On a phone, a text field that was just edited stays focused (keyboard open) while the user taps the
// result player. Tapping media controls does not move focus, and the browser keeps scrolling the page
// back to the focused field whenever the layout changes (the position readout updates every second),
// which makes it impossible to scrub to an exact position. Touching the player ends the editing.
document.addEventListener(
  "pointerdown",
  (ev) => {
    if (ev.pointerType !== "touch") return;
    if (!(ev.target instanceof Element) || !ev.target.closest("#videoRowId")) return;
    const active = document.activeElement;
    if (active instanceof HTMLElement && active.matches("input, textarea, select")) active.blur();
  },
  true
);
