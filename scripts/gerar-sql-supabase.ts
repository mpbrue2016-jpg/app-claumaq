/** Gera os SQLs de preparação do Supabase: `bun scripts/gerar-sql-supabase.ts` */
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { RHINO_SITE_CATEGORIES } from "../src/lib/rhino-catalog-seed";
import { SEEDED_CATALOG_PRODUCTS, toCatalogEquipmentRow } from "../src/lib/rhino-catalog-sync";

import { subcategoryOf } from "../src/lib/subcategories";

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
on conflict (id) do nothing;

-- >>> segurança: só a PRIMEIRA conta vira gestor; cadastros seguintes não ganham acesso sozinhos
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)), new.email);
  if not exists (select 1 from public.user_roles) then
    insert into public.user_roles (user_id, role) values (new.id, 'admin');
  end if;
  return new;
end $$;`;

const columns = [
  "sku",
  "name",
  "category",
  "subcategory",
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
  const row = { ...toCatalogEquipmentRow(item, i), subcategory: subcategoryOf(item) };
  return `insert into public.equipments (${columns.join(", ")}) values (${columns
    .map((c) => q(row[c]))
    .join(", ")}) on conflict (sku) do nothing;`;
});

const guard = `do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'public') then
    raise exception 'PARADO: este banco já tem tabelas. Nada foi alterado.';
  end if;
end $$;`;

// Equipamentos iniciais criados pela migration 0000
const initial: Array<[string, string, string]> = [
  ["CLM-FC10", "Cocção", "Forno Combinado"],
  ["CLM-FF300", "Preparação", "Fatiador de Frios"],
  ["CLM-BP20", "Padaria", "Batedeira Planetária"],
  ["CLM-GC04", "Refrigeração", "Geladeira Comercial"],
  ["CLM-FI02", "Cocção", "Fritadeira Industrial"],
  ["CLM-MI190", "Mobiliário Inox", "Mesa Bancada"],
  ["CLM-GRCS3P", "Refrigeração", "Refrigerador Inox"],
];
const existingRows = [
  ...initial.map(([sku, category, name]) => ({ sku, category, name })),
  ...SEEDED_CATALOG_PRODUCTS.map((p) => ({
    sku: p.sku.toUpperCase(),
    category: p.category,
    name: p.name,
  })),
];

const catalog = [
  "alter table public.equipments add column if not exists subcategory text not null default '';",
  ...categories.map(
    (c) =>
      `insert into public.equipment_categories (name) values (${q(c)}) on conflict (name) do nothing;`,
  ),
  ...inserts,
  ...existingRows.map(
    (r) =>
      `update public.equipments set subcategory = ${q(subcategoryOf(r))} where sku = ${q(r.sku)} and subcategory = '';`,
  ),
].join("\n");

writeFileSync(
  "supabase-setup/instalar_claumaq.sql",
  `-- Cole TUDO no SQL Editor de um projeto Supabase vazio e clique em Run (uma vez).\n-- Gerado por scripts/gerar-sql-supabase.ts\nbegin;\n\n${guard}\n\n${migrations.join("\n\n")}\n\n${extras}\n\n${catalog}\n\ncommit;\n\nselect count(*) as equipamentos_cadastrados from public.equipments;\n`,
);

writeFileSync(
  "supabase-setup/atualizar_catalogo.sql",
  `-- Para um banco JÁ instalado: acrescenta o que faltar. Pode rodar de novo.\nbegin;\n\n${catalog}\n\ncommit;\n`,
);

console.log(`${categories.length} categorias, ${inserts.length} equipamentos`);
