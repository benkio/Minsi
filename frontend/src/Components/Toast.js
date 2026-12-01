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
export function showToast(kind) {
  return function (sticky) {
    return function (message) {
      return function () {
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
        fillMessage(el.querySelector(".toast-body"), message);
        container.appendChild(el);
        try {
          el.addEventListener("hidden.bs.toast", () => {
            // Release Bootstrap's instance registration for auto-hidden and dismissed toasts.
            bootstrap.Toast.getInstance(el)?.dispose();
            el.remove();
          });
          bootstrap.Toast.getOrCreateInstance(el, {
            autohide: !(sticky || critical),
            delay: 5000,
          }).show();
        } catch (err) {
          // Roll back so a failed initialisation doesn't leave an orphan node.
          el.remove();
          throw err;
        }
      };
    };
  };
}
