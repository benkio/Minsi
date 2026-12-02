export const _onResponseClosed = (resp) => (callback) => () => {
  resp.once("close", () => callback());
};
