// Central Supabase configuration (public anon key only — never put service_role keys here).
// Update these values if you restore or create a new Supabase project.
window.SITE_CONFIG = Object.freeze({
  supabaseUrl: "https://jbbfsyyvwqnmkeqpsxyb.supabase.co",
  supabaseAnonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpiYmZzeXl2d3FubWtlcXBzeHliIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk2ODY3MzYsImV4cCI6MjA4NTI2MjczNn0.01zWZRgFBh4B1_Z94n1ytz8FRXEHbnHrt3-uY77r0Bs",
  contactEmail: "iampremacharya@gmail.com",
  githubUsername: "iampremacharya",
  // Optional: paste your Cloudflare Turnstile Site Key after enabling Bot & Abuse Protection in Supabase.
  turnstileSiteKey: ""
});

window.isSafeHttpUrl = function isSafeHttpUrl(rawUrl) {
  if (!rawUrl || typeof rawUrl !== "string") return false;
  try {
    const parsed = new URL(rawUrl.trim(), window.location.href);
    return parsed.protocol === "https:" || parsed.protocol === "http:";
  } catch {
    return false;
  }
};

window.getStoragePathFromPaper = function getStoragePathFromPaper(paper) {
  if (!paper) return null;
  if (typeof paper.storage_path === "string" && paper.storage_path.trim()) {
    return paper.storage_path.trim();
  }
  if (typeof paper.file_url === "string" && paper.file_url.trim()) {
    const match = paper.file_url.match(/\/storage\/v1\/object\/(?:public|sign)\/research_papers\/([^?]+)/);
    if (match && match[1]) {
      try {
        return decodeURIComponent(match[1]);
      } catch {
        return match[1];
      }
    }
  }
  return null;
};

window.TurnstileHelper = (function createTurnstileHelper() {
  let scriptPromise = null;

  function getSiteKey() {
    return (window.SITE_CONFIG.turnstileSiteKey || "").trim();
  }

  function loadScript() {
    if (window.turnstile) return Promise.resolve(window.turnstile);
    if (scriptPromise) return scriptPromise;
    scriptPromise = new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
      script.async = true;
      script.defer = true;
      script.onload = () => resolve(window.turnstile);
      script.onerror = () => reject(new Error("Failed to load Cloudflare Turnstile."));
      document.head.appendChild(script);
    });
    return scriptPromise;
  }

  function mount(containerEl, theme = "auto") {
    const siteKey = getSiteKey();
    let widgetId = null;
    let currentToken = "";

    if (siteKey && containerEl) {
      loadScript().then((turnstile) => {
        if (!turnstile || widgetId !== null) return;
        widgetId = turnstile.render(containerEl, {
          sitekey: siteKey,
          theme,
          callback: (token) => { currentToken = token || ""; },
          "expired-callback": () => { currentToken = ""; },
          "error-callback": () => { currentToken = ""; }
        });
      }).catch(() => {});
    }

    return {
      isEnabled: () => Boolean(siteKey),
      getToken: () => currentToken,
      reset: () => {
        currentToken = "";
        if (window.turnstile && widgetId !== null) {
          try { window.turnstile.reset(widgetId); } catch {}
        }
      }
    };
  }

  return { mount, isEnabled: () => Boolean(getSiteKey()) };
})();

window.formatBackendError = function formatBackendError(error) {
  const raw = (error && error.message ? error.message : String(error || "")).trim();
  const lower = raw.toLowerCase();
  if (
    lower.includes("failed to fetch") ||
    lower.includes("networkerror") ||
    lower.includes("load failed") ||
    lower.includes("fetch failed") ||
    lower.includes("err_name_not_resolved")
  ) {
    return "Backend service is currently unreachable (it may be paused or offline). Please try again later or email " + window.SITE_CONFIG.contactEmail + ".";
  }
  return raw || "Unexpected error. Please try again.";
};
