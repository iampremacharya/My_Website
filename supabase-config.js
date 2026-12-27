// Central Supabase configuration (public anon key only — never put service_role keys here).
// Update these values if you restore or create a new Supabase project.
window.SITE_CONFIG = Object.freeze({
  supabaseUrl: "https://jbbfsyyvwqnmkeqpsxyb.supabase.co",
  supabaseAnonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpiYmZzeXl2d3FubWtlcXBzeHliIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk2ODY3MzYsImV4cCI6MjA4NTI2MjczNn0.01zWZRgFBh4B1_Z94n1ytz8FRXEHbnHrt3-uY77r0Bs",
  contactEmail: "iampremacharya@gmail.com",
  githubUsername: "iampremacharya"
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
