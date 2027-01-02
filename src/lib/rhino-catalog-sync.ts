import { supabase } from "@/integrations/supabase/client";
import { normalizeCategoryName } from "@/lib/categories";
import type { Equipment } from "@/lib/equipments";
import { REFRIRANGEL_CATALOG_PRODUCTS } from "@/lib/refrirangel-catalog-seed";
import { RHINO_CATALOG_PRODUCTS, RHINO_SITE_CATEGORIES } from "@/lib/rhino-catalog-seed";
import { SUPRITECS_CATALOG_PRODUCTS } from "@/lib/supritecs-catalog-seed";
import { COPAMETAL_CATALOG_PRODUCTS } from "@/lib/copametal-catalog-seed";
import { FRILUX_CATALOG_PRODUCTS } from "@/lib/frilux-catalog-seed";
import { UPX_CATALOG_PRODUCTS } from "@/lib/upx-catalog-seed";

export const RHINO_SYNC_FLAG_KEY = "claumaq.catalog_seed_synced.v7";

export const SEEDED_CATALOG_PRODUCTS = [
  ...RHINO_CATALOG_PRODUCTS,
  ...REFRIRANGEL_CATALOG_PRODUCTS,
  ...SUPRITECS_CATALOG_PRODUCTS,
  ...UPX_CATALOG_PRODUCTS,
  ...FRILUX_CATALOG_PRODUCTS,
  ...COPAMETAL_CATALOG_PRODUCTS,
] as const;

export const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(id: string | null | undefined): id is string {
  return Boolean(id && UUID_RE.test(id));
}

export function hasRhinoCatalogSynced(): boolean {
  if (typeof window === "undefined") return false;
  try {
    return window.localStorage.getItem(RHINO_SYNC_FLAG_KEY) === "done";
  } catch {
    return false;
  }
}

const SEED_IMAGE_BY_SKU = new Map(
  SEEDED_CATALOG_PRODUCTS.map((item) => [item.sku.toUpperCase(), item.image_url ?? null]),
);

export function enrichRhinoEquipmentImages(rows: Equipment[]): Equipment[] {
  if (hasRhinoCatalogSynced()) return rows;
  return rows.map((row) => {
    if (row.image_url) return row;
    const seedImg = SEED_IMAGE_BY_SKU.get(row.sku.toUpperCase());
    return seedImg ? { ...row, image_url: seedImg } : row;
  });
}

export function toCatalogEquipmentRow(
  item: (typeof SEEDED_CATALOG_PRODUCTS)[number],
  index: number,
): Equipment {
  const baseMs = new Date("2026-12-02T12:00:00.000Z").getTime();
  return {
    id: `seed-eq-${item.sku.toLowerCase()}`,
    sku: item.sku.toUpperCase(),
    name: item.name,
    category: item.category,
    brand: item.brand,
    model: item.model,
    condition: item.condition,
    tag: item.tag ?? null,
    dimensions: item.dimensions,
    spec: item.spec,
    description: item.description,
    warranty: item.warranty || "Garantia de fábrica",
    stock: item.stock,
    image_url: item.image_url ?? null,
    active: true,
    created_at: new Date(baseMs + index * 60_000).toISOString(),
  };
}

let inFlightSync: Promise<boolean> | null = null;

/**
 * Ensures the attached Rhino, RefriRangel, Supritecs, UPX Solution, and Frilux catalog categories, equipments, and product images exist
 * in Supabase once a staff user is authenticated. Uses a localStorage marker so items later edited/deleted by
 * staff are preserved.
 */
export async function ensureRhinoCatalogSynced(): Promise<boolean> {
  if (typeof window === "undefined") return false;
  if (hasRhinoCatalogSynced()) return false;
  if (inFlightSync) return inFlightSync;

  inFlightSync = (async () => {
    try {
      const [{ data: existingCats, error: catErr }, { data: existingEq, error: eqErr }] =
        await Promise.all([
          supabase.from("equipment_categories").select("name"),
          supabase.from("equipments").select("sku,image_url"),
        ]);
      if (catErr || eqErr) return false;

      const catSet = new Set(
        (existingCats ?? []).map((c) => normalizeCategoryName(c.name).toLowerCase()),
      );
      let changed = false;

      for (const cat of RHINO_SITE_CATEGORIES) {
        if (!catSet.has(cat.toLowerCase())) {
          const { error } = await supabase.from("equipment_categories").insert({ name: cat });
          if (!error) {
            catSet.add(cat.toLowerCase());
            changed = true;
          }
        }
      }

      const existingMap = new Map(
        (existingEq ?? []).map((e) => [e.sku.toUpperCase(), e.image_url ?? null]),
      );

      for (const item of SEEDED_CATALOG_PRODUCTS) {
        const sku = item.sku.toUpperCase();
        const seedImg = item.image_url ?? null;

        if (existingMap.has(sku)) {
          if (!existingMap.get(sku) && seedImg) {
            const { error } = await supabase
              .from("equipments")
              .update({ image_url: seedImg })
              .eq("sku", sku);
            if (!error) changed = true;
          }
          continue;
        }

        const { error } = await supabase.from("equipments").insert({
          sku,
          name: item.name,
          category: item.category,
          brand: item.brand,
          model: item.model,
          condition: item.condition,
          tag: item.tag ?? null,
          dimensions: item.dimensions,
          spec: item.spec,
          description: item.description,
          warranty: item.warranty || null,
          stock: item.stock,
          image_url: seedImg,
          active: true,
        });
        if (!error) {
          existingMap.set(sku, seedImg);
          changed = true;
        }
      }

      try {
        window.localStorage.setItem(RHINO_SYNC_FLAG_KEY, "done");
      } catch {
        // ignore storage restriction
      }
      return changed;
    } finally {
      inFlightSync = null;
    }
  })();

  return inFlightSync;
}
