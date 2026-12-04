export const downloadTextFile = function (filename) {
  return function (text) {
    return function () {
      const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(function () {
        URL.revokeObjectURL(url);
      }, 0);
    };
  };
};

export const readFileTextImpl = function (file) {
  return function () {
    return file.text();
  };
};

// The same chosen file: the very object, or one with the same identity fields.
export const sameFile = function (a) {
  return function (b) {
    return (
      a === b ||
      (a.name === b.name && a.size === b.size && a.lastModified === b.lastModified)
    );
  };
};
