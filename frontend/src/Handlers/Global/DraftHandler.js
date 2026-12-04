export const youtubeApiReady = function () {
  return typeof YT !== "undefined" && typeof YT.Player === "function";
};
