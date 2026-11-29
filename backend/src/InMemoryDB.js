// Object identity comparison, used to unregister only the process handle
// belonging to the request that created it.
export const refEq = (a) => (b) => a === b;
