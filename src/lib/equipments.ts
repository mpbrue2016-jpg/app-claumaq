import { queryOptions } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import type { Tables } from "@/integrations/supabase/types";
import {
  SEEDED_CATALOG_PRODUCTS,
  enrichRhinoEquipmentImages,
  hasRhinoCatalogSynced,
  toCatalogEquipmentRow,
} from "@/lib/rhino-catalog-sync";

export type Equipment = Tables<"equipments">;

export const publicEquipmentsQuery = () =>
  queryOptions({
    queryKey: ["equipments", "public"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipments")
        .select("*")
        .eq("active", true)
        .order("created_at", { ascending: true });
      if (error) throw error;
      const rows = enrichRhinoEquipmentImages(data ?? []);
      if (hasRhinoCatalogSynced()) return rows;

      const skus = new Set(rows.map((r) => r.sku.toUpperCase()));
      const merged = [...rows];
      SEEDED_CATALOG_PRODUCTS.forEach((item, idx) => {
        if (!skus.has(item.sku.toUpperCase())) {
          merged.push(toCatalogEquipmentRow(item, idx));
        }
      });
      return merged;
    },
  });

export const equipmentBySkuQuery = (sku: string) =>
  queryOptions({
    queryKey: ["equipments", "sku", sku],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipments")
        .select("*")
        .eq("sku", sku)
        .maybeSingle();
      if (error) throw error;
      if (data) return enrichRhinoEquipmentImages([data])[0] ?? data;

      const upper = sku.toUpperCase();
      const idx = SEEDED_CATALOG_PRODUCTS.findIndex((p) => p.sku.toUpperCase() === upper);
      const found = idx >= 0 ? SEEDED_CATALOG_PRODUCTS[idx] : undefined;
      return found ? toCatalogEquipmentRow(found, idx) : null;
    },
  });
