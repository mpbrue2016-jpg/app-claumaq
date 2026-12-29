import { describe, expect, it } from "vitest";
import { isExpired, splitInstallments } from "@/lib/claumaq";

describe("regras comerciais", () => {
  it("divide o valor dos equipamentos em 50% + 50%", () => {
    expect(splitInstallments(1, 9000)).toEqual({ total: 9000, first: 4500, second: 4500 });
    expect(splitInstallments(2, 12400)).toEqual({ total: 24800, first: 12400, second: 12400 });
  });
  it("proposta pendente vira vencida depois da validade", () => {
    const today = new Date("2026-12-11T10:00:00Z");
    expect(isExpired("pendente", "2026-12-10", today)).toBe(true);
    expect(isExpired("pendente", "2026-12-11", today)).toBe(false);
    expect(isExpired("aprovada", "2026-12-01", today)).toBe(false);
  });
});
