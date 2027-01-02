import { z } from "zod";
import { normalizeCategoryName } from "@/lib/categories";
import { CONDITIONS } from "@/lib/claumaq";

export const ATTACHED_RHINO_CATALOG = {
  id: "rhino-2025-2026" as const,
  label: "Catálogo Rhino Brasil 2025–2026",
  href: "/assets/aistudio/RHINO_BRASIL_Cat_logo_2025-2026_V3_458496ef.pdf",
};

export const ATTACHED_REFRIRANGEL_CATALOG = {
  id: "refrirangel-catalogo-ii" as const,
  label: "Catálogo RefriRangel II",
  href: "/assets/aistudio/RefriRangel_Cat_logo_II__1__a17c4f51.pdf",
};

export const ATTACHED_SUPRITECS_CATALOG = {
  id: "supritecs-2025" as const,
  label: "Catálogo Supritecs 2025",
  href: "/assets/aistudio/SUPRITECS_CAT_LOGO_2025__1__cd620a52.pdf",
};

export const ATTACHED_COPAMETAL_CATALOG = {
  id: "copametal" as const,
  label: "Catálogo Copa Metal",
};

export const ATTACHED_FRILUX_CATALOG = {
  id: "frilux-2023" as const,
  label: "Catálogo Frilux 2023",
};

export const ATTACHED_UPX_CATALOG = {
  id: "upx-2026" as const,
  label: "Catálogo Geral UPX Solution",
  href: "/assets/aistudio/Catalo_Geral_UPX_Interativo_03_26__1__87290301.pdf",
};

export const catalogPdfProductSchema = z.object({
  sku: z.string().trim().min(2).max(40),
  name: z.string().trim().min(2).max(150),
  category: z.string().trim().min(1).max(40),
  catalogSection: z.string().trim().max(60).default(""),
  brand: z.string().trim().max(60).default(""),
  model: z.string().trim().max(60).default(""),
  condition: z.enum(CONDITIONS).default("Novo"),
  dimensions: z.string().trim().max(80).default(""),
  spec: z.string().trim().max(150).default(""),
  warranty: z.string().trim().max(60).default("Garantia de fábrica"),
  stock: z.coerce.number().int().min(0).max(9999).default(1),
  image_url: z.string().trim().max(500).nullable().optional(),
  description: z.string().trim().max(2000).default(""),
});

export type CatalogPdfProduct = z.infer<typeof catalogPdfProductSchema>;

export interface CatalogPdfExtractionResult {
  catalogTitle: string;
  detectedCategories: string[];
  products: CatalogPdfProduct[];
}

function foldText(value: string): string {
  return value
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .toLowerCase()
    .trim();
}

const CATEGORY_ALIASES: ReadonlyArray<{ keywords: string[]; target: string }> = [
  {
    keywords: [
      "panificacao",
      "amassadeira",
      "padaria",
      "masseira",
      "batedeira",
      "forno de lastro",
      "fermentacao",
      "vitrine seca",
      "balcao caixa",
    ],
    target: "Padaria",
  },
  {
    keywords: [
      "processamento",
      "carne",
      "vegetais",
      "acougue",
      "moedor",
      "serra fita",
      "mixer",
      "fatiador",
      "preparacao",
      "laser 300",
      "brutus",
      "gastronomia",
    ],
    target: "Preparação",
  },
  {
    keywords: [
      "coccao",
      "fogao",
      "fritadeira",
      "chapa",
      "forno combinado",
      "char broiler",
      "estufa",
      "porta pizza",
      "vidro sobre vidro",
      "churrasqueira",
      "secador de pastel",
      "rechaud",
      "marmiteiro",
    ],
    target: "Cocção",
  },
  {
    keywords: [
      "refrigeracao",
      "geladeira",
      "freezer",
      "balcao refrigerado",
      "camara fria",
      "vitrine refrigerada",
      "balcao pop",
      "balcao encosto",
    ],
    target: "Refrigeração",
  },
  {
    keywords: [
      "mobiliario",
      "inox",
      "bancada",
      "mesa",
      "pia",
      "prateleira",
      "estante",
      "copeira",
      "mesa de frango",
    ],
    target: "Mobiliário Inox",
  },
  {
    keywords: ["empacotamento", "vacuo", "seladora", "embalagem", "saco gofrado"],
    target: "Empacotamento",
  },
  {
    keywords: [
      "automacao",
      "combo ",
      "checkout",
      "indicador de peso",
      "impressora termica",
      "leitor de codigo",
      "tabela digital",
      "printer",
      "termo ribbon",
    ],
    target: "Automação",
  },
  {
    keywords: [
      "balanca",
      "thunder",
      "wind d3",
      "blue ul",
      "blue one",
      "slim x",
      "linha care",
      "antropometrica",
    ],
    target: "Balanças",
  },
];

/**
 * Matches a catalog product/section against the site's active category list when possible,
 * falling back to a normalized category name (e.g. "Empacotamento") that staff can add to the site.
 */
export function resolveSiteCategory(
  rawCategory: string,
  catalogSection: string,
  productName: string,
  siteCategories: string[],
): string {
  const byFoldedSite = new Map<string, string>();
  for (const name of siteCategories) {
    const clean = normalizeCategoryName(name);
    if (clean) byFoldedSite.set(foldText(clean), clean);
  }

  const normalizedRaw = normalizeCategoryName(rawCategory);
  if (normalizedRaw) {
    const direct = byFoldedSite.get(foldText(normalizedRaw));
    if (direct) return direct;
  }

  const haystack = foldText(`${rawCategory} ${catalogSection} ${productName}`);
  for (const rule of CATEGORY_ALIASES) {
    if (rule.keywords.some((kw) => haystack.includes(kw))) {
      const existingTarget = byFoldedSite.get(foldText(rule.target));
      if (existingTarget) return existingTarget;
      return rule.target;
    }
  }

  if (normalizedRaw) return normalizedRaw;
  const normalizedSection = normalizeCategoryName(catalogSection);
  if (normalizedSection) {
    const directSection = byFoldedSite.get(foldText(normalizedSection));
    return directSection ?? normalizedSection;
  }

  return siteCategories[0] ?? "Preparação";
}

/** Suggests a site category from the product name; empty when nothing matches. */
export function matchCategoryByKeywords(name: string, siteCategories: string[]): string {
  const haystack = foldText(name);
  const rule = CATEGORY_ALIASES.find((r) => r.keywords.some((kw) => haystack.includes(kw)));
  if (!rule) return "";
  return siteCategories.find((c) => foldText(c) === foldText(rule.target)) ?? rule.target;
}

function cleanSku(rawSku: string, fallbackIndex: number): string {
  const cleaned = rawSku
    .trim()
    .toUpperCase()
    .replace(/\s+/g, "-")
    .replace(/[^A-Z0-9._/-]/g, "")
    .slice(0, 40);
  if (cleaned.length >= 2) return cleaned;
  return `CAT-${String(fallbackIndex + 1).padStart(3, "0")}`;
}

export function normalizeCatalogProduct(
  raw: Record<string, unknown>,
  siteCategories: string[],
  index: number,
): CatalogPdfProduct | null {
  const name = String(raw["name"] ?? "")
    .trim()
    .replace(/\s+/g, " ")
    .slice(0, 150);
  if (name.length < 2) return null;

  const sku = cleanSku(String(raw["sku"] ?? raw["model"] ?? ""), index);
  const catalogSection = String(raw["catalogSection"] ?? raw["catalog_section"] ?? "")
    .trim()
    .replace(/\s+/g, " ")
    .slice(0, 60);
  const category = resolveSiteCategory(
    String(raw["category"] ?? ""),
    catalogSection,
    name,
    siteCategories,
  );
  const brand = String(raw["brand"] ?? "")
    .trim()
    .replace(/\s+/g, " ")
    .slice(0, 60);
  const model =
    String(raw["model"] ?? "")
      .trim()
      .replace(/\s+/g, " ")
      .slice(0, 60) || sku;
  const rawCondition = String(raw["condition"] ?? "").trim();
  const condition = rawCondition === "Usado Revisado" ? "Usado Revisado" : "Novo";
  const dimensions = String(raw["dimensions"] ?? "")
    .trim()
    .replace(/\s+/g, " ")
    .slice(0, 80);
  const spec = String(raw["spec"] ?? "")
    .trim()
    .replace(/\s+/g, " ")
    .slice(0, 150);
  const warranty =
    String(raw["warranty"] ?? "")
      .trim()
      .replace(/\s+/g, " ")
      .slice(0, 60) || "Garantia de fábrica";
  const description = String(raw["description"] ?? "")
    .trim()
    .replace(/\n{3,}/g, "\n\n")
    .slice(0, 2000);
  const parsedStock = Number(raw["stock"]);
  const stock =
    Number.isFinite(parsedStock) && parsedStock >= 0 ? Math.min(9999, Math.round(parsedStock)) : 1;
  const rawImageUrl =
    typeof raw["image_url"] === "string" ? raw["image_url"].trim().slice(0, 500) : "";
  const image_url =
    rawImageUrl && (rawImageUrl.startsWith("/") || rawImageUrl.startsWith("https://"))
      ? rawImageUrl
      : null;

  const result = catalogPdfProductSchema.safeParse({
    sku,
    name,
    category,
    catalogSection,
    brand,
    model,
    condition,
    dimensions,
    spec,
    warranty,
    stock,
    image_url,
    description,
  });

  return result.success ? result.data : null;
}

export function normalizeCatalogExtraction(
  raw: unknown,
  siteCategories: string[],
): CatalogPdfExtractionResult {
  const obj = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const catalogTitle =
    String(obj["catalogTitle"] ?? obj["catalog_title"] ?? "")
      .trim()
      .slice(0, 120) || "Catálogo em PDF";
  const rawProducts = Array.isArray(obj["products"]) ? obj["products"] : [];

  const seenSkus = new Set<string>();
  const products: CatalogPdfProduct[] = [];

  rawProducts.forEach((item, idx) => {
    if (!item || typeof item !== "object") return;
    const normalized = normalizeCatalogProduct(
      item as Record<string, unknown>,
      siteCategories,
      idx,
    );
    if (!normalized) return;

    let uniqueSku = normalized.sku;
    let suffix = 2;
    while (seenSkus.has(uniqueSku)) {
      const tag = `-${suffix++}`;
      uniqueSku = `${normalized.sku.slice(0, 40 - tag.length)}${tag}`;
    }
    seenSkus.add(uniqueSku);

    products.push({ ...normalized, sku: uniqueSku });
  });

  const detectedCategories = Array.from(
    new Set(products.map((p) => p.category).filter(Boolean)),
  ).sort((a, b) => a.localeCompare(b, "pt-BR"));

  return {
    catalogTitle,
    detectedCategories,
    products,
  };
}
