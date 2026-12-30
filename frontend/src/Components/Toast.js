function fillMessage(parent, lines) {
  lines.forEach(({ text, isLink }) => {
    const p = document.createElement("div");
    if (isLink) {
      const a = document.createElement("a");
      a.href = text;
      a.textContent = text;
      a.target = "_blank";
      a.rel = "noopener noreferrer";
      p.appendChild(a);
    } else {
      p.textContent = text;
    }
    parent.appendChild(p);
  });
}

function cloneToast(templateId) {
  const tpl = document.getElementById(templateId);
  return tpl ? tpl.content.firstElementChild.cloneNode(true) : null;
}

// `plan` is computed by Toast.purs (look, message lines, auto-hide). Markup
// lives in the <template>s in index.html. `action` is null or { label, run }:
// it adds a button that runs `run` once and closes the toast.
function show(plan, action) {
  const container = document.getElementById("minsiToasts");
  if (!container) return;
  const el = cloneToast(plan.templateId);
  if (!el) return;
  if (plan.className) el.classList.add(plan.className);
  if (plan.role) el.setAttribute("role", plan.role);
  if (plan.ariaLive) el.setAttribute("aria-live", plan.ariaLive);
  const body = el.querySelector(".toast-body");
  fillMessage(body, plan.lines);
  if (action) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "btn btn-sm btn-light mt-1";
    button.textContent = action.label;
    button.addEventListener(
      "click",
      () => {
        action.run();
        bootstrap.Toast.getInstance(el)?.hide();
      },
      { once: true },
    );
    body.appendChild(button);
  }
  container.appendChild(el);
  try {
    el.addEventListener("hidden.bs.toast", () => {
      // Release Bootstrap's instance registration for auto-hidden and dismissed toasts.
      bootstrap.Toast.getInstance(el)?.dispose();
      el.remove();
    });
    bootstrap.Toast.getOrCreateInstance(el, {
      autohide: plan.autohide,
      delay: plan.delay,
    }).show();
  } catch (err) {
    // Roll back so a failed initialisation doesn't leave an orphan node.
    el.remove();
    throw err;
  }
}

export const _show = (plan) => (action) => () => show(plan, action);
