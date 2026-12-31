/** Gera os SQLs de preparação do Supabase: `bun scripts/gerar-sql-supabase.ts` */
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { RHINO_SITE_CATEGORIES } from "../src/lib/rhino-catalog-seed";
import { SEEDED_CATALOG_PRODUCTS, toCatalogEquipmentRow } from "../src/lib/rhino-catalog-sync";

const q = (v: string | number | boolean | null) =>
  v === null ? "null" : typeof v === "string" ? `'${v.replace(/'/g, "''")}'` : String(v);

const migrations = readdirSync("drizzle/migrations")
  .filter((f) => f.endsWith(".sql"))
  .sort()
  .map((f) => `-- >>> ${f}\n${readFileSync(`drizzle/migrations/${f}`, "utf8").trim()}`);

const extras = `-- >>> categorias do site (não está nas migrations)
create table public.equipment_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);
grant select on public.equipment_categories to anon, authenticated;
grant insert, update, delete on public.equipment_categories to authenticated;
grant all on public.equipment_categories to service_role;
alter table public.equipment_categories enable row level security;
create policy "Public reads categories" on public.equipment_categories for select using (true);
create policy "Staff insert categories" on public.equipment_categories for insert to authenticated with check ((select public.is_staff((select auth.uid()))));
create policy "Staff update categories" on public.equipment_categories for update to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff delete categories" on public.equipment_categories for delete to authenticated using ((select public.is_staff((select auth.uid()))));

-- >>> arquivos (buckets privados)
insert into storage.buckets (id, name, public) values
  ('equipment-photos', 'equipment-photos', false),
  ('invoices', 'invoices', false)
on conflict (id) do nothing;`;

writeFileSync(
  "supabase-setup/01_estrutura.sql",
  `-- Rodar UMA vez, em um projeto Supabase novo e vazio.\nbegin;\n\n${migrations.join("\n\n")}\n\n${extras}\n\ncommit;\n`,
);

const columns = [
  "sku",
  "name",
  "category",
  "brand",
  "model",
  "condition",
  "tag",
  "dimensions",
  "spec",
  "description",
  "warranty",
  "stock",
  "image_url",
  "active",
  "created_at",
] as const;

const categories = [
  ...new Set([
    ...RHINO_SITE_CATEGORIES,
    "Mobiliário Inox",
    ...SEEDED_CATALOG_PRODUCTS.map((p) => p.category),
  ]),
];

const inserts = SEEDED_CATALOG_PRODUCTS.map((item, i) => {
  const row = toCatalogEquipmentRow(item, i);
  return `insert into public.equipments (${columns.join(", ")}) values (${columns
    .map((c) => q(row[c]))
    .join(", ")}) on conflict (sku) do nothing;`;
});

writeFileSync(
  "supabase-setup/02_catalogo.sql",
  `-- Categorias e equipamentos, um por linha. Pode rodar de novo: não duplica.\n-- Gerado por scripts/gerar-sql-supabase.ts\nbegin;\n\n${categories
    .map(
      (c) =>
        `insert into public.equipment_categories (name) values (${q(c)}) on conflict (name) do nothing;`,
    )
    .join("\n")}\n\n${inserts.join("\n")}\n\ncommit;\n`,
);

console.log(`${categories.length} categorias, ${inserts.length} equipamentos`);
