// Esc closes the mobile Tools toast and returns focus to its toggle button.
document.addEventListener("keydown", (ev) => {
  if (ev.key !== "Escape") return;
  const panel = document.getElementById("headerToolsPanel");
  if (!panel || !panel.classList.contains("show")) return;
  if (document.querySelector(".modal.show")) return;
  if (ev.target instanceof Element && ev.target.closest(".modal")) return;
  // Only the mobile toast is closable; on large screens the panel is always shown.
  const toggle = document.querySelector('[aria-controls="headerToolsPanel"]');
  if (!toggle || toggle.offsetParent === null) return;
  bootstrap.Collapse.getOrCreateInstance(panel).hide();
  toggle.focus({ preventScroll: true });
});

// The panel's own close button also returns focus to the Tools toggle.
document.addEventListener("click", (ev) => {
  if (!(ev.target instanceof Element)) return;
  const closeBtn = ev.target.closest("#headerToolsPanel .btn-close");
  if (!closeBtn) return;
  const toggle = document.querySelector('[aria-controls="headerToolsPanel"]');
  if (toggle && toggle.offsetParent !== null) toggle.focus({ preventScroll: true });
});
