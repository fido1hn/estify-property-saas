import { expect, test } from "@playwright/test";

test.describe("unauthenticated application smoke", () => {
  test("redirects the dashboard to login and renders the login form", async ({ page }) => {
    await page.route("**/*", (route) => {
      const url = new URL(route.request().url());
      if (url.hostname === "127.0.0.1" || url.hostname === "localhost") return route.continue();
      return route.abort();
    });
    await page.goto("/dashboard");
    await expect(page).toHaveURL(/\/auth\/login$/);
    await expect(page.getByRole("heading", { name: "Welcome back" })).toBeVisible();
    await expect(page.getByRole("button", { name: "Sign In" })).toBeVisible();
  });
});
