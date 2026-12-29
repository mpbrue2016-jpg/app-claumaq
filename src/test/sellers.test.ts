import { describe, expect, it } from "vitest";
import { canManageSellers, sellerInputSchema } from "@/lib/sellers";

describe("Seller management", () => {
  it("allows only an admin to manage seller accounts", () => {
    expect(canManageSellers(["admin"])).toBe(true);
    expect(canManageSellers(["seller"])).toBe(false);
    expect(canManageSellers([])).toBe(false);
  });

  it("requires a temporary password with at least 8 characters", () => {
    const input = { name: "Marcos Vendedor", email: "marcos@claumaq.com.br", password: "1234567" };
    expect(sellerInputSchema.safeParse(input).success).toBe(false);
    expect(sellerInputSchema.safeParse({ ...input, password: "12345678" }).success).toBe(true);
  });

  it("requires a valid email and a seller name", () => {
    expect(
      sellerInputSchema.safeParse({ name: "M", email: "invalido", password: "12345678" }).success,
    ).toBe(false);
  });
});
