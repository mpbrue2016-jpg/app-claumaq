import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { catalogPdfProductSchema } from "@/lib/catalog-pdf";
import { FRILUX_CATALOG_PRODUCTS } from "@/lib/frilux-catalog-seed";
import { SEEDED_CATALOG_PRODUCTS } from "@/lib/rhino-catalog-sync";

describe("Frilux catalog seed", () => {
  it("has valid items with existing photos", () => {
    expect(FRILUX_CATALOG_PRODUCTS).toHaveLength(169);
    for (const item of FRILUX_CATALOG_PRODUCTS) {
      expect(catalogPdfProductSchema.safeParse(item).success, item.sku).toBe(true);
      expect(existsSync(`public${item.image_url}`), item.sku).toBe(true);
    }
  });

  it("does not repeat SKUs across seeded catalogs", () => {
    const skus = SEEDED_CATALOG_PRODUCTS.map((p) => p.sku.toUpperCase());
    expect(new Set(skus).size).toBe(skus.length);
  });
});
