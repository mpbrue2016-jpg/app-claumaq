import { describe, expect, it } from "vitest";
import { parsePageLines } from "@/lib/catalog-local";
import { matchCategoryByKeywords } from "@/lib/catalog-pdf";

describe("leitura de catálogo sem IA", () => {
  it("usa o maior texto como nome e acha o código", () => {
    const parsed = parsePageLines([
      { text: "R$ 938,00", size: 60 },
      { text: "Amassadeira Gastromaq MBI-05 Basculante", size: 30 },
      { text: "Envio para todo o país", size: 12 },
    ]);
    expect(parsed.name).toBe("Amassadeira Gastromaq MBI-05 Basculante");
    expect(parsed.sku).toBe("MBI-05");
    expect(parsed.description).toContain("Envio para todo o país");
  });

  it("sugere a categoria do site ou deixa em branco", () => {
    expect(matchCategoryByKeywords("Amassadeira 5 kg", ["Padaria"])).toBe("Padaria");
    expect(matchCategoryByKeywords("Item sem pista", ["Padaria"])).toBe("");
  });
});
