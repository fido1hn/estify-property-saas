import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";

const root = new URL("../dist/", import.meta.url).pathname;
const needles = [process.env.SUPABASE_SERVICE_ROLE_KEY, process.env.GEMINI_API_KEY]
  .filter((value) => typeof value === "string" && value.length > 0);

function walk(directory) {
  return readdirSync(directory).flatMap((name) => {
    const path = join(directory, name);
    return statSync(path).isDirectory() ? walk(path) : [path];
  });
}

try {
  const files = walk(root);
  if (files.length === 0) throw new Error("empty build");
  for (const file of files) {
    const contents = readFileSync(file);
    if (needles.some((needle) => contents.includes(Buffer.from(needle)))) {
      console.error("Client build contains a configured server secret.");
      process.exitCode = 1;
      break;
    }
  }
} catch {
  console.error("Build output not found; run the production build first.");
  process.exitCode = 1;
}

if (process.exitCode !== 1) console.log("Client build contains no configured server secret values.");
