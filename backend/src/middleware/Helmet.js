import helmetPkg from "helmet";

export const helmet = helmetPkg({
  referrerPolicy: { policy: "strict-origin-when-cross-origin" },
  contentSecurityPolicy: {
    directives: {
      ...helmetPkg.contentSecurityPolicy.getDefaultDirectives(),
      "script-src": ["'self'", "https://cdn.jsdelivr.net", "https://www.youtube.com", "https://s.ytimg.com"],
      "style-src": ["'self'", "https://cdn.jsdelivr.net", "'unsafe-inline'"],
      "connect-src": ["'self'", "https://cdn.jsdelivr.net", "https://www.youtube.com", "https://s.ytimg.com", "https://i.ytimg.com"],
      "frame-src": ["'self'", "https://www.youtube.com"],
        "img-src": ["'self'", "data:", "https://i.ytimg.com", "https://i.gifer.com"],
      "media-src": ["'self'", "blob:"],
      // Minsi is served over plain HTTP (localhost, LAN, tailnet). Upgrading requests to HTTPS makes
      // browsers on a non-localhost origin (e.g. a phone on http://192.168.x.x) fail to load the
      // page's own CSS, JS and images. Helmet removes the directive when it is null.
      "upgrade-insecure-requests": null,
    },
  },
});
