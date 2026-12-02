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
