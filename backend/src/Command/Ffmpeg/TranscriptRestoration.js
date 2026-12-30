export const _postJson = (url) => (body) => (onSuccess) => (onError) => () => {
    fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body,
    })
        .then(async (response) => {
            const reply = {
                status: response.status,
                ok: response.ok,
                statusText: response.statusText,
                body: await response.text(),
            };
            onSuccess(reply)();
        })
        .catch((err) => {
            onError(err instanceof Error ? err.message : String(err))();
        });
};
