// Esc closes the mobile Tools toast and returns focus to its toggle button.
document.addEventListener("keydown", (ev) => {
  if (ev.key !== "Escape") return;
  const panel = document.getElementById("headerToolsPanel");
  if (!panel || !panel.classList.contains("show")) return;
  if (document.querySelector(".modal.show")) return;
  // Only the mobile toast is closable; on large screens the panel is always shown.
  const toggle = document.querySelector('[aria-controls="headerToolsPanel"]');
  if (!toggle || toggle.offsetParent === null) return;
  bootstrap.Collapse.getOrCreateInstance(panel).hide();
  toggle.focus();
});
