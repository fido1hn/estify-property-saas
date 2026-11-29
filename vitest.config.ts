import { defineConfig } from "vitest/config";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react()],
  test: {
    environment: "jsdom",
    setupFiles: ["./tests/setup.ts"],
    include: ["tests/unit/**/*.test.{ts,tsx}"],
    coverage: {
      provider: "v8",
      reporter: ["text", "html", "lcov"],
      include: ["utils/auth.ts", "utils/constants.tsx"],
      exclude: ["**/*.d.ts"],
      thresholds: { statements: 50, branches: 40, functions: 40, lines: 50 },
    },
  },
});
