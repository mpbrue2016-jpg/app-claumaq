import { describe, expect, it } from "vitest";
import { countInUse, normalizeCategoryName } from "@/lib/categories";

describe("categorias de equipamento", () => {
  it("guarda o nome sem espaços sobrando e com no máximo 40 caracteres", () => {
    expect(normalizeCategoryName("  mobiliário   inox  ")).toBe("mobiliário inox");
    expect(normalizeCategoryName("   ")).toBe("");
    expect(normalizeCategoryName("a".repeat(60))).toHaveLength(40);
  });

  it("conta quantos equipamentos ainda usam a categoria", () => {
    const eq = [{ category: "Cocção" }, { category: "Cocção" }, { category: "Padaria" }];
    expect(countInUse("Cocção", eq)).toBe(2);
    expect(countInUse("Frios", eq)).toBe(0);
  });
});
