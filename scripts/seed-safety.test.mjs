import test from "node:test";
import assert from "node:assert/strict";
import { validateSeedConfig } from "./seed-safety.mjs";

const local = {
  SUPABASE_URL: "http://127.0.0.1:54321",
  SUPABASE_SERVICE_ROLE_KEY: "synthetic-test-value",
  SEED_ENVIRONMENT: "disposable",
  SEED_PROJECT_REF: "estify-property-saas",
};

test("accepts explicitly marked matching local disposable target", () => {
  assert.equal(validateSeedConfig(local), true);
});

test("rejects missing disposable approval", () => {
  assert.throws(() => validateSeedConfig({ ...local, SEED_ENVIRONMENT: "" }));
});

test("rejects missing server credentials or target ref", () => {
  for (const key of ["SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "SEED_PROJECT_REF"]) {
    const config = { ...local };
    delete config[key];
    assert.throws(() => validateSeedConfig(config));
  }
});

test("rejects mismatched project references", () => {
  assert.throws(() => validateSeedConfig({ ...local, SEED_PROJECT_REF: "another-project" }));
});

test("rejects malformed URL and unsupported protocol", () => {
  assert.throws(() => validateSeedConfig({ ...local, SUPABASE_URL: "not-a-url" }));
  assert.throws(() => validateSeedConfig({ ...local, SUPABASE_URL: "ftp://127.0.0.1" }));
});

test("rejects remote targets unless separately opted in", () => {
  const remote = { ...local, SUPABASE_URL: "https://demo-ref.supabase.co", SEED_PROJECT_REF: "demo-ref" };
  assert.throws(() => validateSeedConfig(remote));
  assert.equal(validateSeedConfig({ ...remote, SEED_ALLOW_REMOTE_DISPOSABLE: "true" }), true);
});
