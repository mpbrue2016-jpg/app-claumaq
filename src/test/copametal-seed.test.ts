import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { catalogPdfProductSchema } from "@/lib/catalog-pdf";
import { COPAMETAL_CATALOG_PRODUCTS } from "@/lib/copametal-catalog-seed";

describe("Copa Metal catalog seed", () => {
  it("has valid items with existing photos", () => {
    expect(COPAMETAL_CATALOG_PRODUCTS).toHaveLength(81);
    for (const item of COPAMETAL_CATALOG_PRODUCTS) {
      expect(catalogPdfProductSchema.safeParse(item).success, item.sku).toBe(true);
      expect(existsSync(`public${item.image_url}`), item.sku).toBe(true);
    }
  });
});
