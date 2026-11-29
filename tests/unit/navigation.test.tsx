import { describe, expect, it } from "vitest";
import { getNavItemsForRole, PAGE_SIZE } from "../../utils/constants";
import { UserRole } from "../../types";

describe("role-aware navigation", () => {
  it("uses the documented page size", () => {
    expect(PAGE_SIZE).toBe(10);
  });

  it("shows property management links to owners and admins", () => {
    for (const role of [UserRole.Owner, UserRole.Admin]) {
      const ids = getNavItemsForRole(role).map(({ id }) => id);
      expect(ids).toContain("properties");
      expect(ids).toContain("tenants");
      expect(ids).toContain("staff");
    }
  });

  it("does not show owner/admin property management links to staff or tenants", () => {
    for (const role of [UserRole.Staff, UserRole.Tenant]) {
      const ids = getNavItemsForRole(role).map(({ id }) => id);
      expect(ids).not.toContain("properties");
      expect(ids).not.toContain("tenants");
      expect(ids).not.toContain("staff");
    }
  });
});
