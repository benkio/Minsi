import fs from "node:fs";
import path from "node:path";
import { JSDOM } from "jsdom";

export const loadIndexHtmlIntoDom = function () {
  const candidates = [
    path.resolve(process.cwd(), "../public/index.html"),
    path.resolve(process.cwd(), "public/index.html"),
  ];
  const htmlPath = candidates.find((p) => fs.existsSync(p));
  if (htmlPath == null) {
    throw new Error(
      "Could not find public/index.html (tried: " + candidates.join(", ") + ")"
    );
  }
  const html = fs.readFileSync(htmlPath, "utf8");
  // a real origin, so that localStorage is available to the code under test
  const dom = new JSDOM(html, { url: "http://localhost/" });
  globalThis.window = dom.window;
  globalThis.document = dom.window.document;
};

export const hasStickyResultVideoAndCopyButton = function () {
  const doc = globalThis.document;
  const card = doc.getElementById("videoRowId");
  const button = doc.getElementById("copyResultPositionButton");
  return (
    card != null &&
    card.classList.contains("sticky-result-video") &&
    button != null &&
    button.tagName === "BUTTON"
  );
};
