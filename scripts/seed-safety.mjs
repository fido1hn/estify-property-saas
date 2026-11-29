export function validateSeedConfig(env) {
  if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_ROLE_KEY || env.SEED_ENVIRONMENT !== "disposable" || !env.SEED_PROJECT_REF) {
    throw new Error("Seeding requires the disposable environment marker, project reference, URL, and server key.");
  }

  let target;
  try {
    target = new URL(env.SUPABASE_URL);
  } catch {
    throw new Error("SUPABASE_URL must be a valid URL.");
  }
  if (target.protocol !== "http:" && target.protocol !== "https:") throw new Error("SUPABASE_URL must use HTTP or HTTPS.");
  const localTarget = ["localhost", "127.0.0.1"].includes(target.hostname);
  if (!localTarget && target.hostname.split(".")[0] !== env.SEED_PROJECT_REF) throw new Error("Supabase project does not match SEED_PROJECT_REF.");
  if (localTarget && env.SEED_PROJECT_REF !== "estify-property-saas") {
    throw new Error("Local Supabase project reference must match this repository project.");
  }
  if (!["localhost", "127.0.0.1"].includes(target.hostname) && env.SEED_ALLOW_REMOTE_DISPOSABLE !== "true") {
    throw new Error("Remote seeding requires explicit SEED_ALLOW_REMOTE_DISPOSABLE=true.");
  }
  return true;
}
