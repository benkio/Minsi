// Writes text to the clipboard. The async Clipboard API only exists in secure contexts (HTTPS or
// localhost), so a phone opening Minsi over http://<lan-ip> has no navigator.clipboard: fall back to
// the legacy execCommand("copy"), which still works there when called from a user gesture.
export const copyTextImpl = function (text) {
  return function () {
    if (window.isSecureContext && navigator.clipboard && navigator.clipboard.writeText) {
      return navigator.clipboard.writeText(text);
    }
    return new Promise(function (resolve, reject) {
      const area = document.createElement("textarea");
      area.value = text;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.top = "0";
      area.style.left = "0";
      area.style.opacity = "0";
      // 16px keeps iOS from zooming; the element is only focused for the copy.
      area.style.fontSize = "16px";
      // Inside an open Bootstrap modal the focus trap would steal focus from an element outside it.
      const host = document.querySelector(".modal.show") || document.body;
      host.appendChild(area);
      area.focus({ preventScroll: true });
      area.select();
      area.setSelectionRange(0, text.length);
      let ok = false;
      try {
        ok = document.execCommand("copy");
      } catch (e) {
        ok = false;
      }
      area.remove();
      if (ok) resolve();
      else reject(new Error("copying is not allowed here (the browser blocked it)"));
    });
  };
};
