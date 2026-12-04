function fillMessage(parent, message) {
  String(message)
    .split("<br>")
    .forEach((line) => {
      const p = document.createElement("div");
      if (/^https?:\/\//.test(line)) {
        const a = document.createElement("a");
        a.href = line;
        a.textContent = line;
        a.target = "_blank";
        a.rel = "noopener noreferrer";
        p.appendChild(a);
      } else {
        p.textContent = line;
      }
      parent.appendChild(p);
    });
}

function cloneToast(templateId) {
  const tpl = document.getElementById(templateId);
  return tpl ? tpl.content.firstElementChild.cloneNode(true) : null;
}

// kind: "success" | "error" | "critical". Markup lives in the <template>s in
// index.html. Sticky toasts stay until closed; the others auto-hide.
// `action` is null or { label, run }: it adds a button that runs `run` once and closes the toast.
function show(kind, sticky, message, action) {
  const container = document.getElementById("minsiToasts");
  if (!container) return;
  const critical = kind === "critical";
  const el = cloneToast(
    critical ? "minsiCriticalToastTemplate" : "minsiToastTemplate",
  );
  if (!el) return;
  if (!critical) {
    const isError = kind === "error";
    el.classList.add(isError ? "text-bg-danger" : "text-bg-success");
    el.setAttribute("role", isError ? "alert" : "status");
    el.setAttribute("aria-live", isError ? "assertive" : "polite");
  }
  const body = el.querySelector(".toast-body");
  fillMessage(body, message);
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
      autohide: !(sticky || critical),
      delay: action ? 8000 : 5000,
    }).show();
  } catch (err) {
    // Roll back so a failed initialisation doesn't leave an orphan node.
    el.remove();
    throw err;
  }
}

export function showToast(kind) {
  return function (sticky) {
    return function (message) {
      return function () {
        show(kind, sticky, message, null);
      };
    };
  };
}

export function showActionToast(message) {
  return function (label) {
    return function (run) {
      return function () {
        show("success", false, message, { label: label, run: run });
      };
    };
  };
}
