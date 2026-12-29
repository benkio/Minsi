// DOM helpers for Test.Handlers.WorkbenchDomSpec. They operate on the jsdom
// document loaded by Test.Components.HtmlComponentsSpec.loadIndexHtmlIntoDom.

export const makeEvent = function (type) {
  return function () {
    return new globalThis.window.Event(type, { bubbles: true });
  };
};

export const makeKeydown = function (key) {
  return function () {
    return new globalThis.window.KeyboardEvent("keydown", { key: key, bubbles: true });
  };
};

export const subtitleRowCount = function (tableId) {
  return function () {
    return globalThis.document.querySelectorAll("#" + tableId + " tbody tr").length;
  };
};

export const minsiLogEntryCount = function (logId) {
  return function () {
    const log = globalThis.document.getElementById(logId);
    return log == null ? -1 : log.querySelectorAll("li").length;
  };
};

export const clickRemoveButtonOfRow = function (tableId) {
  return function (index) {
    return function () {
      const rows = globalThis.document.querySelectorAll("#" + tableId + " tbody tr");
      const button = rows[index] == null ? null : rows[index].querySelector(".removeSubtitleButton");
      if (button != null) button.click();
    };
  };
};

// Clicks the button with the given class in the row at `index` of the table.
export const clickButtonOfRow = function (tableId) {
  return function (buttonClass) {
    return function (index) {
      return function () {
        const rows = globalThis.document.querySelectorAll("#" + tableId + " tbody tr");
        const button = rows[index] == null ? null : rows[index].querySelector("." + buttonClass);
        if (button != null) button.click();
      };
    };
  };
};

export const clearLocalStorage = function () {
  globalThis.window.localStorage.clear();
};

// Moves the jsdom page to `pathAndQuery` (same origin), as if opened with that URL.
export const setPageUrl = function (pathAndQuery) {
  return function () {
    globalThis.window.history.replaceState(null, "", pathAndQuery);
  };
};

export const pageSearch = function () {
  return globalThis.window.location.search;
};

// Pretends a file was chosen in the file input with the given id.
export const fakeChosenFile = function (inputId) {
  return function () {
    const input = globalThis.document.getElementById(inputId);
    const file = { name: "clip.mp4" };
    const list = { length: 1, 0: file, item: (i) => (i === 0 ? file : null) };
    Object.defineProperty(input, "files", { configurable: true, get: () => list });
  };
};

// A stand-in for the YouTube player API, so the code that waits for it goes on at once.
export const installYoutubeApiStub = function () {
  globalThis.YT = { Player: function () {} };
};

export const removeYoutubeApiStub = function () {
  delete globalThis.YT;
};

// A stand-in for Bootstrap's Toast that records each toast shown, with the options it got.
export const installBootstrapToastStub = function () {
  const shown = [];
  globalThis.__minsiShownToasts = shown;
  globalThis.bootstrap = {
    Toast: {
      getOrCreateInstance: (el, options) => ({ show: () => shown.push({ el: el, options: options }) }),
      getInstance: () => null,
    },
  };
};

export const removeBootstrapToastStub = function () {
  delete globalThis.bootstrap;
  delete globalThis.__minsiShownToasts;
};

// The toasts shown since the stub was installed: kind, message lines, auto-hide and its delay.
export const shownToasts = function () {
  return (globalThis.__minsiShownToasts || []).map(({ el, options }) => {
    const body = el.querySelector(".toast-body");
    const lines = body == null ? [] : Array.from(body.children).filter((c) => c.tagName === "DIV");
    const kind = el.classList.contains("text-bg-success")
      ? "success"
      : el.classList.contains("text-bg-danger")
        ? "error"
        : "critical";
    return {
      kind: kind,
      message: lines.map((l) => l.textContent).join("\n"),
      autohide: options.autohide === true,
      delay: typeof options.delay === "number" ? options.delay : -1,
    };
  });
};

// Clicks the action button (e.g. "Undo") of the toast shown at `index`.
export const clickToastAction = function (index) {
  return function () {
    const entry = (globalThis.__minsiShownToasts || [])[index];
    const button = entry == null ? null : entry.el.querySelector(".toast-body button");
    if (button != null) button.click();
  };
};

// Records the text files the page starts downloading (Blob content and the link's file name).
export const installDownloadSpy = function () {
  const downloads = [];
  globalThis.__minsiDownloads = downloads;
  globalThis.__minsiOriginalBlob = globalThis.Blob;
  const OriginalBlob = globalThis.Blob;
  globalThis.Blob = class extends OriginalBlob {
    constructor(parts, options) {
      super(parts, options);
      downloads.push({ name: "", content: parts.map(String).join("") });
    }
  };
  globalThis.window.HTMLAnchorElement.prototype.click = function () {
    const last = downloads[downloads.length - 1];
    if (last != null) last.name = this.download;
  };
};

export const removeDownloadSpy = function () {
  if (globalThis.__minsiOriginalBlob) globalThis.Blob = globalThis.__minsiOriginalBlob;
  delete globalThis.__minsiOriginalBlob;
  delete globalThis.__minsiDownloads;
};

export const startedDownloads = function () {
  return (globalThis.__minsiDownloads || []).map((d) => ({ name: d.name, content: d.content }));
};

export const clickElementById = function (id) {
  return function () {
    const el = globalThis.document.getElementById(id);
    if (el != null) el.click();
  };
};

// A stand-in for the async Clipboard API in a secure context: records each text written, and
// accepts it (succeed = true) or rejects it with "denied" (succeed = false).
export const installClipboardSpy = function (succeed) {
  return function () {
    const writes = [];
    globalThis.__minsiClipboardWrites = writes;
    Object.defineProperty(globalThis.window, "isSecureContext", { configurable: true, get: () => true });
    const nav = globalThis.navigator;
    globalThis.__minsiOriginalClipboard = Object.getOwnPropertyDescriptor(nav, "clipboard");
    Object.defineProperty(nav, "clipboard", {
      configurable: true,
      value: {
        writeText: (text) => {
          writes.push(text);
          return succeed ? Promise.resolve() : Promise.reject(new Error("denied"));
        },
      },
    });
  };
};

export const removeClipboardSpy = function () {
  const nav = globalThis.navigator;
  const original = globalThis.__minsiOriginalClipboard;
  if (original) Object.defineProperty(nav, "clipboard", original);
  else delete nav.clipboard;
  delete globalThis.__minsiOriginalClipboard;
  delete globalThis.__minsiClipboardWrites;
};

export const clipboardWrites = function () {
  return (globalThis.__minsiClipboardWrites || []).slice();
};

// jsdom does not load media: give the element a known duration (seconds).
export const setMediaDuration = function (media) {
  return function (seconds) {
    return function () {
      Object.defineProperty(media, "duration", { value: seconds, configurable: true });
    };
  };
};

export const setMediaCurrentTime = function (media) {
  return function (seconds) {
    return function () {
      Object.defineProperty(media, "currentTime", { value: seconds, configurable: true, writable: true });
    };
  };
};
