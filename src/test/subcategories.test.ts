import { describe, expect, it } from "vitest";
import { SEEDED_CATALOG_PRODUCTS } from "@/lib/rhino-catalog-sync";
import { OTHER_SUBCATEGORY, subcategoryOf } from "@/lib/subcategories";

describe("subcategories", () => {
  it("groups every seeded product", () => {
    const ungrouped = SEEDED_CATALOG_PRODUCTS.filter((p) => subcategoryOf(p) === OTHER_SUBCATEGORY);
    expect(ungrouped.map((p) => p.sku)).toEqual([]);
  });

  it("keeps the subcategory typed in the panel", () => {
    expect(subcategoryOf({ category: "Cocção", name: "Forno", subcategory: "Lastro" })).toBe(
      "Lastro",
    );
  });
});
