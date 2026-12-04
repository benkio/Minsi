export const dispatchBubbling = function (name) {
  return function (target) {
    return function () {
      // the Event constructor of the target's own window (the page's, not the script's global)
      const view = (target.ownerDocument && target.ownerDocument.defaultView) || window;
      target.dispatchEvent(new view.Event(name, { bubbles: true }));
    };
  };
};
