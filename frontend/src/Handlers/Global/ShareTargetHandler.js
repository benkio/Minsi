export const queryParam = (name) => () =>
  new URLSearchParams(window.location.search).get(name) || "";

// Drops the share parameters so a reload does not apply the same link again.
export const clearQuery = () => {
  window.history.replaceState(null, "", window.location.pathname + window.location.hash);
};
