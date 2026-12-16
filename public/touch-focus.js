// On a phone, a text field that was just edited stays focused (keyboard open) while the user taps the
// result player. Tapping media controls does not move focus, and the browser keeps scrolling the page
// back to the focused field whenever the layout changes (the position readout updates every second),
// which makes it impossible to scrub to an exact position. Touching the player ends the editing.
//
// Closing the keyboard resizes the screen and the browser may scroll the page while it settles, so the
// scroll position is held for a moment after the field is released. The hold ends early as soon as the
// user scrolls on their own.
const HOLD_MS = 900;
let holdUntil = 0;
let holdY = 0;
let holding = false;

function endHold() {
  holdUntil = 0;
}

function hold() {
  if (holding) return;
  holding = true;
  const step = () => {
    if (performance.now() < holdUntil) {
      if (Math.abs(window.scrollY - holdY) > 1) window.scrollTo(window.scrollX, holdY);
      requestAnimationFrame(step);
    } else {
      holding = false;
    }
  };
  requestAnimationFrame(step);
}

// A deliberate scroll gesture (not the one that started on the player) cancels the hold.
document.addEventListener("touchmove", endHold, { passive: true });
document.addEventListener("wheel", endHold, { passive: true });

document.addEventListener(
  "pointerdown",
  (ev) => {
    if (ev.pointerType !== "touch") return;
    if (!(ev.target instanceof Element) || !ev.target.closest("#videoRowId")) return;
    const active = document.activeElement;
    if (!(active instanceof HTMLElement) || !active.matches("input, textarea, select")) return;
    holdY = window.scrollY;
    holdUntil = performance.now() + HOLD_MS;
    active.blur();
    hold();
  },
  true
);
