import { describe, expect, it } from "vitest";
import { mapDbRoleToUserRole } from "../../utils/auth";
import { UserRole } from "../../types";

describe("mapDbRoleToUserRole", () => {
  it.each([
    ["owner", UserRole.Owner],
    ["admin", UserRole.Admin],
    ["staff", UserRole.Staff],
    ["tenant", UserRole.Tenant],
  ])("maps %s to its UI role", (dbRole, expected) => {
    expect(mapDbRoleToUserRole(dbRole)).toBe(expected);
  });

  it("preserves the current fallback for unknown and missing role values", () => {
    // Document current behavior; authorization hardening is intentionally separate.
    expect(mapDbRoleToUserRole("unexpected-role")).toBe(UserRole.Owner);
    expect(mapDbRoleToUserRole(null)).toBe(UserRole.Owner);
  });
});
