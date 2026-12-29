import { queryOptions } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { RHINO_SITE_CATEGORIES } from "@/lib/rhino-catalog-seed";
import { hasRhinoCatalogSynced, isUuid } from "@/lib/rhino-catalog-sync";

export type EquipmentCategory = { id: string; name: string; created_at: string };

/** Category names are stored trimmed, with single spaces, up to 40 characters. */
export function normalizeCategoryName(raw: string) {
  return raw.trim().replace(/\s+/g, " ").slice(0, 40);
}

/** How many equipments still use this category name. */
export function countInUse(name: string, equipments: { category: string }[]) {
  return equipments.filter((e) => e.category === name).length;
}

export const categoriesQuery = () =>
  queryOptions({
    queryKey: ["categories"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipment_categories")
        .select("id,name,created_at")
        .order("name");
      if (error) throw error;
      const rows = (data ?? []) as EquipmentCategory[];
      if (hasRhinoCatalogSynced()) return rows;

      const seen = new Set(rows.map((r) => normalizeCategoryName(r.name).toLowerCase()));
      const merged = [...rows];
      for (const name of RHINO_SITE_CATEGORIES) {
        if (!seen.has(name.toLowerCase())) {
          seen.add(name.toLowerCase());
          merged.push({
            id: `rhino-cat-${name.toLowerCase().replace(/[^a-z0-9]+/g, "-")}`,
            name,
            created_at: "2026-12-02T12:00:00.000Z",
          });
        }
      }
      return merged.sort((a, b) => a.name.localeCompare(b.name, "pt-BR"));
    },
  });

export async function addCategory(raw: string) {
  const name = normalizeCategoryName(raw);
  if (!name) return { ok: false as const, message: "Informe o nome da categoria." };
  const { error } = await supabase.from("equipment_categories").insert({ name });
  if (error)
    return {
      ok: false as const,
      message:
        error.code === "23505"
          ? `A categoria "${name}" já existe.`
          : "Não foi possível criar a categoria.",
    };
  return { ok: true as const, name };
}

/** Renames the category and moves the equipments that were using the old name. */
export async function renameCategory(id: string, raw: string, oldName: string) {
  const name = normalizeCategoryName(raw);
  if (!name) return { ok: false as const, message: "Informe o novo nome da categoria." };
  if (!isUuid(id)) {
    const { data: existing } = await supabase
      .from("equipment_categories")
      .select("id")
      .eq("name", oldName)
      .maybeSingle();
    if (!existing) {
      const created = await addCategory(name);
      return created.ok
        ? { ok: true as const, name: created.name, moved: 0 }
        : { ok: false as const, message: created.message };
    }
    id = existing.id;
  }
  const { error } = await supabase.from("equipment_categories").update({ name }).eq("id", id);
  if (error)
    return {
      ok: false as const,
      message:
        error.code === "23505"
          ? `A categoria "${name}" já existe.`
          : "Não foi possível renomear a categoria.",
    };
  const { data: using } = await supabase.from("equipments").select("id").eq("category", oldName);
  await supabase.from("equipments").update({ category: name }).eq("category", oldName);
  return { ok: true as const, name, moved: using?.length ?? 0 };
}

export async function deleteCategory(id: string) {
  if (!isUuid(id)) return { ok: true as const };
  const { error } = await supabase.from("equipment_categories").delete().eq("id", id);
  if (error) return { ok: false as const, message: "Não foi possível excluir a categoria." };
  return { ok: true as const };
}
