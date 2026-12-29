import fs from "node:fs";
import path from "node:path";
import { describe, expect, test } from "vitest";
import {
  normalizeCatalogExtraction,
  normalizeCatalogProduct,
  resolveSiteCategory,
} from "@/lib/catalog-pdf";
import { REFRIRANGEL_CATALOG_PRODUCTS } from "@/lib/refrirangel-catalog-seed";
import { RHINO_CATALOG_PRODUCTS } from "@/lib/rhino-catalog-seed";
import { SUPRITECS_CATALOG_PRODUCTS } from "@/lib/supritecs-catalog-seed";
import { UPX_CATALOG_PRODUCTS } from "@/lib/upx-catalog-seed";

const SITE_CATEGORIES = ["Cocção", "Mobiliário Inox", "Padaria", "Preparação", "Refrigeração"];

describe("catalog PDF normalization and site category mapping", () => {
  test("maps catalog sections to existing site categories", () => {
    expect(
      resolveSiteCategory(
        "Panificação",
        "PANIFICAÇÃO",
        "Batedeira Planetária 10 L",
        SITE_CATEGORIES,
      ),
    ).toBe("Padaria");
    expect(
      resolveSiteCategory(
        "Processamento de Carne e Vegetais",
        "PROCESSAMENTO DE CARNE E VEGETAIS",
        "Moedor de Carne 12",
        SITE_CATEGORIES,
      ),
    ).toBe("Preparação");
    expect(
      resolveSiteCategory(
        "Empacotamento",
        "EMPACOTAMENTO",
        "Seladora a Vácuo 20 m³/h",
        SITE_CATEGORIES,
      ),
    ).toBe("Empacotamento");
    expect(
      resolveSiteCategory(
        "Balcão Pop",
        "BALCÃO POP",
        "Balcão Pop Refrigerado 1500 mm",
        SITE_CATEGORIES,
      ),
    ).toBe("Refrigeração");
    expect(
      resolveSiteCategory("Vitrine Seca", "VITRINE SECA", "Vitrine Seca 1250 mm", SITE_CATEGORIES),
    ).toBe("Padaria");
    expect(
      resolveSiteCategory(
        "Estufas com Porta Pizza",
        "Estufas com Porta Pizza",
        "Estufa Porta Pizza Individual",
        SITE_CATEGORIES,
      ),
    ).toBe("Cocção");
    expect(
      resolveSiteCategory(
        "Linha Complementar",
        "Linha Complementar",
        "Rechaud de Mesa Inox",
        SITE_CATEGORIES,
      ),
    ).toBe("Cocção");
    expect(
      resolveSiteCategory(
        "Linha Complementar",
        "Linha Complementar",
        "Copeira em Aço Inox",
        SITE_CATEGORIES,
      ),
    ).toBe("Mobiliário Inox");
    expect(
      resolveSiteCategory(
        "Linha Complementar",
        "Linha Complementar",
        "Mesa de Frango em Aço Inox",
        SITE_CATEGORIES,
      ),
    ).toBe("Mobiliário Inox");
    expect(
      resolveSiteCategory(
        "Linha Thunder",
        "Linha Thunder",
        "Balança Thunder com Torre 32 kg",
        SITE_CATEGORIES,
      ),
    ).toBe("Balanças");
    expect(
      resolveSiteCategory("Automação", "Automação", "Combo Restaurante Wind D3", SITE_CATEGORIES),
    ).toBe("Automação");
    expect(
      resolveSiteCategory(
        "Gastronomia",
        "Gastronomia",
        "Fatiador de Frios Automático Brutus",
        SITE_CATEGORIES,
      ),
    ).toBe("Preparação");
  });

  test("normalizes extracted catalog products, deduplicates SKUs, and enforces field limits", () => {
    const extraction = normalizeCatalogExtraction(
      {
        catalogTitle: "Catálogo Rhino 2025-2026",
        products: [
          {
            sku: " bati-10b110 ",
            name: "Batedeira Planetária 10 L",
            category: "Panificação",
            catalogSection: "PANIFICAÇÃO",
            brand: "Rhino",
            model: "BATI-10B110 / BATI-10B220",
            dimensions: "42 x 45 x 62 cm",
            spec: "10 L • 400 W • 3 velocidades",
            image_url: "/assets/rhino/BATI-10B110.jpg",
            description:
              "Batedeira planetária com estrutura em aço carbono e tigela em aço inoxidável de 10 L.",
          },
          {
            sku: "BATI-10B110",
            name: "Batedeira Planetária 10 L (Variante)",
            category: "Padaria",
            catalogSection: "PANIFICAÇÃO",
            brand: "Rhino",
            model: "BATI-10B220",
            dimensions: "42 x 45 x 62 cm",
            spec: "10 L • 220 V",
            description: "Mesmo equipamento em outra listagem.",
          },
        ],
      },
      SITE_CATEGORIES,
    );

    expect(extraction.products).toHaveLength(2);
    expect(extraction.products[0]?.sku).toBe("BATI-10B110");
    expect(extraction.products[0]?.category).toBe("Padaria");
    expect(extraction.products[0]?.image_url).toBe("/assets/rhino/BATI-10B110.jpg");
    expect(extraction.products[1]?.sku).toBe("BATI-10B110-2");
    expect(normalizeCatalogProduct({ name: "A", sku: "X" }, SITE_CATEGORIES, 0)).toBeNull();
  });

  test("assigns an existing local Rhino web image to every Rhino catalog product", () => {
    expect(RHINO_CATALOG_PRODUCTS).toHaveLength(18);
    for (const item of RHINO_CATALOG_PRODUCTS) {
      expect(item.image_url).toBeTruthy();
      expect(item.image_url).toMatch(/^\/assets\/rhino\/[A-Z0-9-]+\.(jpg|png|webp)$/);
      const rel = item.image_url!.replace(/^\//, "");
      const abs = path.resolve(process.cwd(), "public", rel);
      expect(fs.existsSync(abs)).toBe(true);
      expect(fs.statSync(abs).size).toBeGreaterThan(5_000);
    }
  });

  test("assigns an existing local RefriRangel web image to every RefriRangel catalog product", () => {
    expect(REFRIRANGEL_CATALOG_PRODUCTS).toHaveLength(22);
    for (const item of REFRIRANGEL_CATALOG_PRODUCTS) {
      expect(item.image_url).toBeTruthy();
      expect(item.image_url).toMatch(/^\/assets\/refrirangel\/[A-Z0-9-]+\.(jpg|png|webp)$/);
      const rel = item.image_url!.replace(/^\//, "");
      const abs = path.resolve(process.cwd(), "public", rel);
      expect(fs.existsSync(abs)).toBe(true);
      expect(fs.statSync(abs).size).toBeGreaterThan(5_000);
    }
  });

  test("assigns an existing local Supritecs image to every Supritecs catalog product", () => {
    expect(SUPRITECS_CATALOG_PRODUCTS).toHaveLength(40);
    const skus = new Set<string>();
    for (const item of SUPRITECS_CATALOG_PRODUCTS) {
      expect(skus.has(item.sku)).toBe(false);
      skus.add(item.sku);
      expect(["Cocção", "Mobiliário Inox"]).toContain(item.category);
      expect(item.image_url).toBeTruthy();
      expect(item.image_url).toMatch(/^\/assets\/supritecs\/[A-Z0-9-]+\.(jpg|png|webp)$/);
      const rel = item.image_url!.replace(/^\//, "");
      const abs = path.resolve(process.cwd(), "public", rel);
      expect(fs.existsSync(abs)).toBe(true);
      expect(fs.statSync(abs).size).toBeGreaterThan(5_000);
    }
  });

  test("assigns an existing local UPX Solution image to every UPX catalog product", () => {
    expect(UPX_CATALOG_PRODUCTS).toHaveLength(44);
    const skus = new Set<string>();
    for (const item of UPX_CATALOG_PRODUCTS) {
      expect(skus.has(item.sku)).toBe(false);
      skus.add(item.sku);
      expect(["Balanças", "Automação", "Preparação"]).toContain(item.category);
      expect(item.image_url).toBeTruthy();
      expect(item.image_url).toMatch(/^\/assets\/upx\/[A-Z0-9-]+\.(jpg|png|webp)$/);
      const rel = item.image_url!.replace(/^\//, "");
      const abs = path.resolve(process.cwd(), "public", rel);
      expect(fs.existsSync(abs)).toBe(true);
      expect(fs.statSync(abs).size).toBeGreaterThan(5_000);
    }
  });
});
