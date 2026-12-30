export const _postJson = (url) => (headers) => (body) => (timeout) => (onOk) => (onErr) => () => {
  fetch(url, {
    method: "POST",
    headers: Object.fromEntries(headers.map((h) => [h.name, h.value])),
    body,
    signal: AbortSignal.timeout(timeout),
  }).then(
    async (res) => onOk({ status: res.status, body: await res.text() })(),
    (e) => onErr(String(e))()
  );
};
