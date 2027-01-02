-- Cole TUDO no SQL Editor de um projeto Supabase vazio e clique em Run (uma vez).
-- Gerado por scripts/gerar-sql-supabase.ts
begin;

do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'public') then
    raise exception 'PARADO: este banco já tem tabelas. Nada foi alterado.';
  end if;
end $$;

-- >>> 0000_claumaq_core.sql
create type public.app_role as enum ('admin', 'seller');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  email text,
  created_at timestamptz not null default now()
);
grant select, update on public.profiles to authenticated;
grant all on public.profiles to service_role;
alter table public.profiles enable row level security;

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade not null,
  role public.app_role not null,
  unique (user_id, role)
);
grant select on public.user_roles to authenticated;
grant all on public.user_roles to service_role;
alter table public.user_roles enable row level security;

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.user_roles where user_id = _user_id and role = _role) $$;

create or replace function public.is_staff(_user_id uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.user_roles where user_id = _user_id) $$;

revoke execute on function public.has_role(uuid, public.app_role) from public, anon;
grant execute on function public.has_role(uuid, public.app_role) to authenticated, service_role;
revoke execute on function public.is_staff(uuid) from public, anon;
grant execute on function public.is_staff(uuid) to authenticated, service_role;

create policy "Own roles readable" on public.user_roles for select to authenticated
using (user_id = (select auth.uid()));
create policy "Staff read profiles" on public.profiles for select to authenticated
using ((select public.is_staff((select auth.uid()))));
create policy "Own profile update" on public.profiles for update to authenticated
using (id = (select auth.uid())) with check (id = (select auth.uid()));

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)), new.email);
  insert into public.user_roles (user_id, role)
  values (new.id, case when not exists (select 1 from public.user_roles where role = 'admin') then 'admin'::public.app_role else 'seller'::public.app_role end)
  on conflict do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

create table public.equipments (
  id uuid primary key default gen_random_uuid(),
  sku text not null unique,
  name text not null,
  category text not null,
  brand text not null default '',
  model text not null default '',
  condition text not null default 'Novo',
  tag text,
  dimensions text not null default '',
  spec text not null default '',
  description text not null default '',
  warranty text,
  stock integer not null default 1,
  image_url text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index equipments_category_idx on public.equipments (category);
grant select on public.equipments to anon, authenticated;
grant insert, update, delete on public.equipments to authenticated;
grant all on public.equipments to service_role;
alter table public.equipments enable row level security;
create policy "Public reads active" on public.equipments for select to anon using (active);
create policy "Auth reads" on public.equipments for select to authenticated
using (active or (select public.is_staff((select auth.uid()))));
create policy "Staff insert" on public.equipments for insert to authenticated with check ((select public.is_staff((select auth.uid()))));
create policy "Staff update" on public.equipments for update to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff delete" on public.equipments for delete to authenticated using ((select public.is_staff((select auth.uid()))));

create table public.quote_requests (
  id uuid primary key default gen_random_uuid(),
  protocol bigint generated always as identity,
  equipment_id uuid references public.equipments(id) on delete set null,
  equipment_name text not null check (char_length(equipment_name) between 1 and 200),
  customer_name text not null check (char_length(customer_name) between 2 and 120),
  whatsapp text not null check (char_length(whatsapp) between 10 and 20),
  quantity integer not null default 1 check (quantity between 1 and 999),
  cep text check (cep is null or char_length(cep) <= 10),
  city text check (city is null or char_length(city) <= 80),
  uf text check (uf is null or char_length(uf) <= 2),
  status text not null default 'nova' check (status in ('nova','proposta','arquivada')),
  created_at timestamptz not null default now()
);
create index quote_requests_equipment_idx on public.quote_requests (equipment_id);
create index quote_requests_created_idx on public.quote_requests (created_at desc);
grant insert on public.quote_requests to anon, authenticated;
grant select, update, delete on public.quote_requests to authenticated;
grant all on public.quote_requests to service_role;
alter table public.quote_requests enable row level security;
create policy "Anyone can request" on public.quote_requests for insert to anon, authenticated with check (status = 'nova');
create policy "Staff read requests" on public.quote_requests for select to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff update requests" on public.quote_requests for update to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff delete requests" on public.quote_requests for delete to authenticated using ((select public.is_staff((select auth.uid()))));

create table public.proposals (
  id uuid primary key default gen_random_uuid(),
  number bigint generated always as identity (start with 412),
  request_id uuid references public.quote_requests(id) on delete set null,
  equipment_id uuid references public.equipments(id) on delete set null,
  seller_id uuid,
  customer_name text not null,
  whatsapp text not null,
  address text not null default '',
  cep text not null default '',
  document text not null default '',
  equipment_name text not null,
  equipment_details text not null default '',
  quantity integer not null default 1,
  unit_price numeric(12,2) not null default 0,
  carrier text not null default '',
  freight_mode text not null default '',
  freight_value numeric(12,2) not null default 0,
  freight_deadline text not null default '',
  freight_notes text not null default '',
  valid_until date not null default (current_date + 8),
  status text not null default 'pendente' check (status in ('pendente','aprovada','cancelada')),
  order_number bigint,
  order_stage text,
  inst1_method text,
  inst1_paid_at timestamptz,
  inst1_receipt text,
  inst2_method text,
  inst2_paid_at timestamptz,
  inst2_receipt text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index proposals_request_idx on public.proposals (request_id);
create index proposals_equipment_idx on public.proposals (equipment_id);
create index proposals_created_idx on public.proposals (created_at desc);
grant select, insert, update, delete on public.proposals to authenticated;
grant all on public.proposals to service_role;
alter table public.proposals enable row level security;
create policy "Staff select proposals" on public.proposals for select to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff insert proposals" on public.proposals for insert to authenticated with check ((select public.is_staff((select auth.uid()))));
create policy "Staff update proposals" on public.proposals for update to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff delete proposals" on public.proposals for delete to authenticated using ((select public.is_staff((select auth.uid()))));

create sequence public.order_number_seq start 189;
grant usage on sequence public.order_number_seq to authenticated;
create or replace function public.proposals_before_update()
returns trigger language plpgsql set search_path = public as $$
begin
  new.updated_at := now();
  if new.status = 'aprovada' and new.order_number is null then
    new.order_number := nextval('public.order_number_seq');
    if new.order_stage is null then new.order_stage := 'confirmado'; end if;
  end if;
  return new;
end $$;
create trigger proposals_bu before update on public.proposals for each row execute function public.proposals_before_update();

create table public.proposal_events (
  id uuid primary key default gen_random_uuid(),
  proposal_id uuid not null references public.proposals(id) on delete cascade,
  label text not null,
  actor text not null default '',
  created_at timestamptz not null default now()
);
create index proposal_events_proposal_idx on public.proposal_events (proposal_id, created_at);
grant select, insert, delete on public.proposal_events to authenticated;
grant all on public.proposal_events to service_role;
alter table public.proposal_events enable row level security;
create policy "Staff select events" on public.proposal_events for select to authenticated using ((select public.is_staff((select auth.uid()))));
create policy "Staff insert events" on public.proposal_events for insert to authenticated with check ((select public.is_staff((select auth.uid()))));
create policy "Staff delete events" on public.proposal_events for delete to authenticated using ((select public.is_staff((select auth.uid()))));

insert into public.equipments (sku,name,category,brand,model,condition,tag,dimensions,spec,description,warranty,stock) values
('CLM-FC10','Forno Combinado Elétrico 10 GNs','Cocção','Prática','C-MAX 10','Novo','Destaque','92 x 86 x 110 cm','220V/380V Trifásico • Vapor Direto','Forno combinado profissional em aço inox 304 para cozinhas de alta produção, com controle digital de temperatura e injeção de vapor.','Garantia de fábrica',2),
('CLM-FF300','Fatiador de Frios Automático 300mm','Preparação','Bermar','BM-30 NR','Novo','Lançamento','62 x 52 x 48 cm','220V Monofásico • Lâmina 300mm','Fatiador automático com proteção NR-12, disco em aço temperado e regulagem milimétrica para frios, queijos e carnes.','Garantia de fábrica',3),
('CLM-BP20','Batedeira Planetária Industrial 20L','Padaria','G.Paniz','BP-20','Usado Revisado','Oferta','54 x 66 x 88 cm','220V • 3 Velocidades • Cuba Inox','Batedeira planetária revisada com garantia CLAUMAQ, acompanha globo, raquete e espiral para massas leves e médias.','Garantia 90 dias',1),
('CLM-GC04','Geladeira Comercial Inox 4 Portas','Refrigeração','Gelopar','GPRO-4P','Novo','Destaque','140 x 78 x 205 cm','220V • +1°C a +7°C • 1.050 Litros','Refrigerador vertical com controlador digital, degelo automático e prateleiras reguláveis para cozinha industrial.','Garantia de fábrica',2),
('CLM-FI02','Fritadeira Industrial Dupla 2 Cubas','Cocção','Venâncio','FI-2C','Novo','Oferta','80 x 72 x 92 cm','Gás GLP • 2x 18 Litros • Termostato','Fritadeira de piso em aço inoxidável com zona fria de óleo e recuperação térmica rápida para alta demanda.','Garantia de fábrica',4),
('CLM-MI190','Mesa Bancada Inox 304 com Prateleira','Mobiliário Inox','CLAUMAQ Inox','MB-190','Novo','Lançamento','190 x 70 x 90 cm','Aço Inox 304 • Tampo Reforçado','Bancada lisa sanitária com prateleira gradeada inferior e sapatas niveladoras para área de manipulação.','Garantia de fábrica',6),
('CLM-GRCS3P','Refrigerador Inox 3 Portas Gelopar','Refrigeração','Gelopar','GRCS-3P','Usado Revisado','Oferta','185 x 78 x 205 cm','+1°C a +7°C • 220V','Refrigerador comercial vertical de 3 portas em aço inox, ideal para cozinhas industriais, restaurantes, padarias e açougues. Equipamento revisado pela equipe técnica da CLAUMAQ em Osasco/SP, com controlador digital de temperatura, degelo automático e garantia de 90 dias.','Garantia 90 dias',1);

-- >>> 0001_equipment_photos_policies.sql
CREATE POLICY "Staff upload equipment photos" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'equipment-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY "Staff read equipment photos" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'equipment-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY "Staff delete equipment photos" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'equipment-photos' AND (SELECT public.is_staff((SELECT auth.uid()))));

-- >>> 0002_create_banners.sql
CREATE TABLE public.banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  subtitle text NOT NULL DEFAULT '',
  cta_label text NOT NULL DEFAULT 'Solicitar proposta',
  image_url text NOT NULL DEFAULT '',
  link_sku text,
  position int NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.banners TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.banners TO authenticated;
GRANT ALL ON public.banners TO service_role;
ALTER TABLE public.banners ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read active banners" ON public.banners FOR SELECT USING (active OR public.is_staff(auth.uid()));
CREATE POLICY "Staff insert banners" ON public.banners FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "Staff update banners" ON public.banners FOR UPDATE TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "Staff delete banners" ON public.banners FOR DELETE TO authenticated USING (public.is_staff(auth.uid()));
INSERT INTO public.banners (title, subtitle, cta_label, image_url, link_sku, position) VALUES
('Fornos combinados com condição especial','Asse, grelhe e cozinhe no vapor com um só equipamento. 50% no pedido + 50% na entrega.','Quero meu forno','/__l5e/assets-v1/3325014a-a6a3-46ca-a705-6325b58cc1f7/CLM-FC10.jpg','CLM-FC10',1),
('Padaria completa: batedeiras planetárias','Massas leves e produção contínua para padarias e confeitarias.','Ver batedeira','/__l5e/assets-v1/83863402-ac34-44f4-861b-91347f6acb0f/CLM-BP20.jpg','CLM-BP20',2),
('Fritadeiras industriais a pronta entrega','Alta produção para lanchonetes e restaurantes.','Ver fritadeira','/__l5e/assets-v1/b4dfcac3-2f4e-4af0-9dd0-55cde2dc37f3/CLM-FI02.jpg','CLM-FI02',3),
('Refrigeração profissional inox','Conserve seus insumos com segurança e economia de energia.','Ver geladeira','/__l5e/assets-v1/5abb52cc-9ac1-45bc-be10-4c32ba398cad/CLM-GC04.jpg','CLM-GC04',4),
('Mobiliário inox 304 para sua cozinha','Bancadas e mesas em aço inox para cozinhas industriais.','Ver bancada','/__l5e/assets-v1/b565a41f-fc71-4de8-bee0-55056a2c3535/CLM-MI190.jpg','CLM-MI190',5);

-- >>> 0003_banners_read_policies.sql
DROP POLICY "Public read active banners" ON public.banners;
CREATE POLICY "Anon read active banners" ON public.banners FOR SELECT TO anon USING (active);
CREATE POLICY "Auth read banners" ON public.banners FOR SELECT TO authenticated USING (active OR (select public.is_staff((select auth.uid()))));

-- >>> 0004_proposal_invoice.sql
ALTER TABLE public.proposals ADD COLUMN invoice_number text, ADD COLUMN invoice_pdf_url text, ADD COLUMN invoice_xml_url text, ADD COLUMN invoice_issued_at timestamptz;

-- >>> 0005_invoices_storage_policies.sql
CREATE POLICY "Staff read invoices" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'invoices' AND (SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY "Staff upload invoices" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'invoices' AND (SELECT public.is_staff((SELECT auth.uid()))));
CREATE POLICY "Staff delete invoices" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'invoices' AND (SELECT public.is_staff((SELECT auth.uid()))));

-- >>> categorias do site (não está nas migrations)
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
end $$;

alter table public.equipments add column if not exists subcategory text not null default '';
insert into public.equipment_categories (name) values ('Automação') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Balanças') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Cocção') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Empacotamento') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Mobiliário Inox') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Padaria') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Preparação') on conflict (name) do nothing;
insert into public.equipment_categories (name) values ('Refrigeração') on conflict (name) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BATI-10B110', 'Batedeira Planetária 10 L', 'Padaria', 'Batedeiras', 'Rhino', 'BATI-10B110 / BATI-10B220', 'Novo', null, '42 x 45 x 62 cm', '10 L • 400 W • 105-127V / 220V • 3 velocidades', 'Batedeira planetária industrial Rhino com tigela em aço inoxidável de 10 L (diâmetro 27,5 cm) e capacidade de amassado de 1,5 kg. Motor de 400 W com 3 velocidades de trabalho (110 / 178 / 390 rpm), estrutura em aço carbono, alavanca de elevação e grade protetora. Disponível em 105-127 V / 60 Hz monofásico (BATI-10B110) e 220 V / 60 Hz bifásico (BATI-10B220). Acompanha globo batedor, gancho amassador e pá misturadora em aço inox. Peso: 44,8 kg.', 'Garantia de fábrica', 2, '/assets/rhino/BATI-10B110.jpg', true, '2026-12-02T12:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BATI-20B110', 'Batedeira Planetária 20 L', 'Padaria', 'Batedeiras', 'Rhino', 'BATI-20B110 / BATI-20B220', 'Novo', 'Destaque', '43 x 56 x 78 cm', '20 L • 750 W • 105-127V / 220V • 3 velocidades', 'Batedeira planetária industrial Rhino com tigela em aço inoxidável de 20 L (diâmetro 34,5 cm) e capacidade de amassado de 4,5 kg. Motor de 750 W com 3 velocidades de trabalho (105 / 180 / 408 rpm), estrutura em aço carbono, alavanca de elevação e grade protetora. Disponível em 105-127 V / 60 Hz monofásico (BATI-20B110) e 220 V / 60 Hz bifásico (BATI-20B220). Acompanha globo batedor, gancho amassador e pá misturadora em aço inox. Peso: 61 kg.', 'Garantia de fábrica', 2, '/assets/rhino/BATI-20B110.jpg', true, '2026-12-02T12:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BATI-30B110', 'Batedeira Planetária 26.5 L', 'Padaria', 'Batedeiras', 'Rhino', 'BATI-30B110 / BATI-30B220', 'Novo', null, '44 x 55 x 86 cm', '26,5 L • 1100 W • 105-127V / 220V • Manivela', 'Batedeira planetária industrial Rhino com tigela em aço inoxidável de 26,5 L (diâmetro 37 cm) e capacidade de amassado de 5,25 kg. Motor de 1100 W com 3 velocidades de trabalho (105 / 180 / 408 rpm), estrutura em aço carbono, manivela para ajustar a altura da tigela e grade protetora. Disponível em 105-127 V / 60 Hz monofásico (BATI-30B110) e 220 V / 60 Hz bifásico (BATI-30B220). Acompanha globo batedor, gancho amassador e pá misturadora em aço inox. Peso: 65,2 kg.', 'Garantia de fábrica', 2, '/assets/rhino/BATI-30B110.jpg', true, '2026-12-02T12:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BATI-40XB110', 'Batedeira Planetária 40 L', 'Padaria', 'Batedeiras', 'Rhino', 'BATI-40XB110 / BATI-40XB220', 'Novo', null, '54 x 61 x 117 cm', '40 L • 1500 W • 127V / 220V • 3 velocidades', 'Batedeira planetária industrial Rhino com tigela em aço inoxidável de 40 L (diâmetro 42,5 cm) e capacidade de amassado de 9 kg. Motor de 1500 W com 3 velocidades de trabalho (125 / 204 / 580 rpm), estrutura em aço carbono, alavanca de elevação e grade protetora. Disponível em 127 V / 60 Hz monofásico (BATI-40XB110) e 220 V / 60 Hz bifásico (BATI-40XB220). Acompanha globo batedor, gancho amassador e pá misturadora em aço inox. Peso: 150 kg.', 'Garantia de fábrica', 1, '/assets/rhino/BATI-40XB110.jpg', true, '2026-12-02T12:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BATI-60B220', 'Batedeira Planetária 60 L', 'Padaria', 'Batedeiras', 'Rhino', 'BATI-60B220', 'Novo', null, '65.2 x 72.4 x 130 cm', '60 L • 2000 W • 220V Bifásico • Manivela', 'Batedeira planetária industrial Rhino de alta capacidade com tigela em aço inoxidável de 60 L (diâmetro 48,5 cm) e capacidade de amassado de 12 kg. Motor de 2000 W com 3 velocidades de trabalho (74 / 150 / 288 rpm), voltagem 220 V / 60 Hz (bifásico), estrutura em aço carbono, manivela para ajuste de altura da tigela e grade protetora. Acompanha globo batedor, gancho amassador e pá misturadora em aço inox. Peso: 190 kg.', 'Garantia de fábrica', 1, '/assets/rhino/BATI-60B220.jpg', true, '2026-12-02T12:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('AMASA-10B110', 'Masseira Espiral 10 L', 'Padaria', 'Masseiras e Misturadoras', 'Rhino', 'AMASA-10B110 / AMASA-10B220', 'Novo', 'Lançamento', '30 x 48 x 60 cm', '10 L • 4 kg massa • 750 W • Temporizador 60 min', 'Masseira profissional Rhino com dupla ação giratória (gancho e tigela giram ao mesmo tempo) e haste refinadora para uma massa fina, uniforme e homogênea. Tigela em aço inoxidável de 10 L (diâmetro 28 cm), capacidade de amassado de 4 kg, motor de 750 W e estrutura em ferro. Equipada com temporizador de 60 minutos, botão de parada de emergência e grade protetora. Disponível em 127 V / 60 Hz monofásico (AMASA-10B110) e 220 V / 60 Hz bifásico (AMASA-10B220). Peso: 45 kg.', 'Garantia de fábrica', 2, '/assets/rhino/AMASA-10B110.png', true, '2026-12-02T12:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('AMASA-20B110', 'Masseira Espiral 20 L', 'Padaria', 'Masseiras e Misturadoras', 'Rhino', 'AMASA-20B110 / AMASA-20B220', 'Novo', null, '39 x 65 x 85 cm', '20 L • 12 kg massa • 1100 W • Temporizador 60 min', 'Masseira profissional Rhino com dupla ação giratória (gancho e tigela giram simultaneamente) e haste refinadora para massas homogêneas. Tigela em aço inoxidável de 20 L (diâmetro 35 cm), capacidade de amassado de 12 kg, motor de 1100 W e estrutura em ferro. Conta com temporizador de 60 minutos, botão de parada de emergência e grade protetora. Disponível em 127 V / 60 Hz monofásico (AMASA-20B110) e 220 V / 60 Hz bifásico (AMASA-20B220). Peso: 96 kg.', 'Garantia de fábrica', 2, '/assets/rhino/AMASA-20B110.jpg', true, '2026-12-02T12:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('AMASA-40B220', 'Masseira Espiral 40 L', 'Padaria', 'Masseiras e Misturadoras', 'Rhino', 'AMASA-40B220', 'Novo', null, '48 x 75 x 105 cm', '40 L • 24 kg massa • 2600 W • 180-220V Bifásico', 'Masseira industrial Rhino para panificação com tigela em aço inoxidável de 40 L (diâmetro 45 cm) e capacidade de amassado de 24 kg. Motor de 2600 W, voltagem 180-220 V / 60 Hz (bifásico), estrutura em ferro, temporizador de 60 minutos, botão de parada de emergência e grade protetora. Dupla ação giratória com haste refinadora para mistura homogênea. Peso: 131 kg.', 'Garantia de fábrica', 1, '/assets/rhino/AMASA-40B220.jpg', true, '2026-12-02T12:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('AMASA-50B220', 'Masseira Espiral 50 L', 'Padaria', 'Masseiras e Misturadoras', 'Rhino', 'AMASA-50B220', 'Novo', null, '53 x 80 x 103 cm', '50 L • 30 kg massa • 3000 W • 180-220V Bifásico', 'Masseira industrial Rhino de alta produção com tigela em aço inoxidável de 50 L (diâmetro 50 cm) e capacidade de amassado de 30 kg. Motor de 3000 W, alimentação 180-220 V / 60 Hz (bifásico), estrutura em ferro, temporizador de 60 minutos, botão de parada de emergência e grade protetora. Dupla ação giratória com haste refinadora. Peso: 135 kg.', 'Garantia de fábrica', 1, '/assets/rhino/AMASA-50B220.jpg', true, '2026-12-02T12:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('MOCA-12B110', 'Moedor de Carne Nº 12', 'Preparação', 'Moedores, Serras e Mixers', 'Rhino', 'MOCA-12B110 / MOCA-12B220', 'Novo', 'Destaque', '22 x 39 x 43 cm', '180 kg/h • 1 CV • Bocal Nº 12 • Aço Inox', 'Moedor de carne comercial Rhino nº 12 com capacidade de produção de 180 kg/h e motor de 1 CV. Unidade de moenda desmontável com disco, bocal, caracol, bandeja (21 x 37 x 5 cm e 37 x 24 x 10 cm) e gabinete em aço inoxidável. Sistema de engrenagem (1 engrenagem e 1 pinhão). Disponível em 127 V / 60 Hz monofásico (MOCA-12B110) e 220 V / 60 Hz bifásico (MOCA-12B220). Inclui embutidor, 2 discos (6 e 8 mm) e empurrador de carne. Peso: 24,5 kg.', 'Garantia de fábrica', 3, '/assets/rhino/MOCA-12B110.jpg', true, '2026-12-02T12:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SICA-222B110', 'Serra Fita para Açougues 222 cm', 'Preparação', 'Moedores, Serras e Mixers', 'Rhino', 'SICA-222B110 / SICA-222B220', 'Novo', null, '70 x 69.5 x 170 cm', 'Fita 222 cm (87") • 1500 W (2 hp) • Corte 36 cm', 'Serra fita para açougues Rhino com fita de corte de 222 cm / 87" (4 dentes por polegada) e altura máxima de corte de 36 cm. Motor de 2 hp (1500 W), mesa de trabalho fixa (67,8 x 55,5 cm) e canal de corte em aço inoxidável, corpo em aço carbono com pintura eletrostática livre de chumbo. Possui limpadores para gordura e resíduos, 2 rodas com freio, 2 pés niveladores com borracha e 2 fixos. Disponível em 110-127 V (SICA-222B110) e 220 V (SICA-222B220). Inclui bandeja de resíduos e 2 fitas de corte. Peso: 90,2 kg.', 'Garantia de fábrica', 2, '/assets/rhino/SICA-222B110.jpg', true, '2026-12-02T12:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SICA-295RB110', 'Serra Fita para Açougues 295 cm', 'Preparação', 'Moedores, Serras e Mixers', 'Rhino', 'SICA-295RB110 / SICA-295RB220', 'Novo', null, '91 x 92 x 197.5 cm', 'Fita 295 cm (116") • 1500 W (2 hp) • Corte 56 cm', 'Serra fita industrial Rhino para açougues com fita de corte de 295 cm / 116" (4 dentes por polegada) e altura máxima de corte de 56 cm. Motor de 2 hp (1500 W), mesa fixa (81,5 x 35,5 cm) e mesa móvel (83 x 43,5 cm) em aço inoxidável, corpo em aço carbono com pintura eletrostática livre de chumbo. Equipada com botão de parada de emergência, limpadores de gordura e resíduos, 4 rodas (2 com freio), 2 pés niveladores com borracha e 2 fixos. Disponível em 110-127 V e 220 V. Inclui bandeja de resíduos e 2 fitas de corte. Peso: 166,8 kg.', 'Garantia de fábrica', 1, '/assets/rhino/SICA-295RB110.png', true, '2026-12-02T12:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('TURLIC-280B110', 'Mixer Industrial 280 W', 'Preparação', 'Moedores, Serras e Mixers', 'Rhino', 'TURLIC-280B110 / TURLIC-280B220', 'Novo', 'Lançamento', 'Corpo 36.5 cm • Braço 24.5 cm • Altura 58 cm', '10 L • 280 W • 6000-20000 rpm • Braço Inox Removível', 'Mixer industrial Rhino de 280 W para preparações até 10 L, com velocidade variável de 6000 a 20000 rpm e pegador ergonômico com regulador de velocidade. Braço removível de 24,5 cm e lâmina de 4,5 cm em aço inoxidável para fácil limpeza, com carcaça em plástico PA66 + CF60. Disponível em 127 V / 60 Hz monofásico (TURLIC-280B110) e 220 V / 60 Hz bifásico (TURLIC-280B220). Inclui acessório para substituição da lâmina. Peso: 2,1 kg.', 'Garantia de fábrica', 4, '/assets/rhino/TURLIC-280B110.jpg', true, '2026-12-02T12:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EVAC-20B110', 'Seladora a Vácuo 20 m³/h', 'Empacotamento', 'Seladoras a Vácuo', 'Rhino', 'EVAC-20B110 / EVAC-20B220', 'Novo', 'Destaque', '55 x 50 x 50 cm', '20 m³/h • Vácuo 900 W • Selagem 500 W • Barra 41 cm', 'Seladora a vácuo de câmara Rhino com bomba de 20 m³/h, potência de vácuo de 900 W e selagem de 500 W. Conta com 5 ciclos pré-configurados, barra de selagem de 41 cm, câmara de vácuo de 45 x 45 x 9 cm, câmara e gabinete em aço inoxidável de grau alimentício e tampa em poliacrilato. Disponível em 110 V / 60 Hz monofásico (EVAC-20B110) e 220 V / 60 Hz bifásico (EVAC-20B220). Óleo para empacotadora disponível como acessório. Peso: 90 kg.', 'Garantia de fábrica', 2, '/assets/rhino/EVAC-20B110.png', true, '2026-12-02T12:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EVAC-40B220', 'Seladora a Vácuo Dupla Câmara 40 m³/h', 'Empacotamento', 'Seladoras a Vácuo', 'Rhino', 'EVAC-40B220', 'Novo', null, '127 x 65 x 126 cm', '40 m³/h • Dupla Câmara • 4 Barras 51 cm • 220V Bifásico', 'Seladora a vácuo industrial Rhino com dupla câmara de vácuo (57 x 51,5 x 4 cm), bomba de 40 m³/h (2 x 20 m³/h), potência de vácuo de 1800 W e selagem de 600 W. Equipada com 4 barras de selagem de 51 cm, campânula, câmaras e gabinete em aço inoxidável de grau alimentício. Alimentação 220 V / 60 Hz (bifásico). Óleo para empacotadora disponível como acessório. Peso: 218 kg.', 'Garantia de fábrica', 1, '/assets/rhino/EVAC-40B220.png', true, '2026-12-02T12:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BOVAC-20A', 'Sacos Gofrados para Vácuo 15 x 20 cm', 'Empacotamento', 'Sacos para Vácuo', 'Rhino', 'BOVAC-20A', 'Novo', null, '15 x 20 cm', 'Certificação FDA • Gofrado 170-200 micras • Liso 80 micras', 'Sacos gofrados Rhino modelo BOVAC-20A (15 x 20 cm) para embalagem a vácuo de líquidos, sólidos e pós, preservando frescura, textura e vida útil dos alimentos. Fabricados em polietileno de grau alimentício e poliamida com certificação FDA, espessura de 170-200 micras no lado gofrado e 80 micras no lado liso para extração eficiente do ar e vedação hermética.', 'Garantia de fábrica', 20, '/assets/rhino/BOVAC-20A.jpg', true, '2026-12-02T12:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BOVAC-23A', 'Sacos Gofrados para Vácuo 20 x 30 cm', 'Empacotamento', 'Sacos para Vácuo', 'Rhino', 'BOVAC-23A', 'Novo', null, '20 x 30 cm', 'Certificação FDA • Gofrado 170-200 micras • Liso 80 micras', 'Sacos gofrados Rhino modelo BOVAC-23A (20 x 30 cm) para embalagem a vácuo de líquidos, sólidos e pós, preservando frescura, textura e vida útil dos alimentos. Fabricados em polietileno de grau alimentício e poliamida com certificação FDA, espessura de 170-200 micras no lado gofrado e 80 micras no lado liso.', 'Garantia de fábrica', 20, '/assets/rhino/BOVAC-23A.jpg', true, '2026-12-02T12:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BOVAC-25A', 'Sacos Gofrados para Vácuo 20 x 25 cm', 'Empacotamento', 'Sacos para Vácuo', 'Rhino', 'BOVAC-25A', 'Novo', null, '20 x 25 cm', 'Certificação FDA • Gofrado 170-200 micras • Liso 80 micras', 'Sacos gofrados Rhino modelo BOVAC-25A (20 x 25 cm) para embalagem a vácuo de líquidos, sólidos e pós, preservando frescura, textura e vida útil dos alimentos. Fabricados em polietileno de grau alimentício e poliamida com certificação FDA, espessura de 170-200 micras no lado gofrado e 80 micras no lado liso.', 'Garantia de fábrica', 20, '/assets/rhino/BOVAC-25A.jpg', true, '2026-12-02T12:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VR1250', 'Vitrine Refrigerada 1250 mm', 'Refrigeração', 'Vitrines Refrigeradas', 'RefriRangel', 'Vitrine Refrigerada 1250', 'Novo', 'Destaque', '125 x 60 x 110 cm', '264 L • 5° a 15°C • 118 kWh/mês • 1/4 HP', 'Vitrine refrigerada RefriRangel (1250 x 600 x 1100 mm) para resfriamento e exposição de doces, tortas e bebidas em geral. Revestimento externo em fórmica branca e interno com chapa branca, sistema de refrigeração com evaporadores nas laterais, capacidade de 264 litros, consumo de 118 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-VR1250.webp', true, '2026-12-02T12:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BC600', 'Balcão Caixa 600 mm', 'Padaria', 'Balcões Caixa', 'RefriRangel', 'Balcão Caixa 600', 'Novo', null, '60 x 58 x 110 cm', 'Temperatura ambiente • Gaveta • Portas deslizantes', 'Balcão caixa RefriRangel (600 x 580 x 1100 mm) para exposição e conservação de doces e embalados em temperatura ambiente. Revestido em chapa branca com prateleiras em pintura epóxi, gaveta para caixa, portas traseiras deslizantes e pés de alumínio ajustáveis. Ideal para padarias, confeitarias, lanchonetes e empórios.', 'Garantia de fábrica', 3, '/assets/refrirangel/RR-BC.webp', true, '2026-12-02T12:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BC800', 'Balcão Caixa 800 mm', 'Padaria', 'Balcões Caixa', 'RefriRangel', 'Balcão Caixa 800', 'Novo', null, '80 x 58 x 110 cm', 'Temperatura ambiente • Gaveta • Portas deslizantes', 'Balcão caixa RefriRangel (800 x 580 x 1100 mm) para exposição e conservação de doces e embalados em temperatura ambiente. Revestido em chapa branca com prateleiras em pintura epóxi, gaveta para caixa, portas traseiras deslizantes e pés de alumínio ajustáveis. Ideal para padarias, confeitarias, lanchonetes e empórios.', 'Garantia de fábrica', 3, '/assets/refrirangel/RR-BC.webp', true, '2026-12-02T12:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BC1000', 'Balcão Caixa 1000 mm', 'Padaria', 'Balcões Caixa', 'RefriRangel', 'Balcão Caixa 1000', 'Novo', null, '100 x 58 x 110 cm', 'Temperatura ambiente • Gaveta • Portas deslizantes', 'Balcão caixa RefriRangel (1000 x 580 x 1100 mm) para exposição e conservação de doces e embalados em temperatura ambiente. Revestido em chapa branca com prateleiras em pintura epóxi, gaveta para caixa, portas traseiras deslizantes e pés de alumínio ajustáveis. Ideal para padarias, confeitarias, lanchonetes e empórios.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BC.webp', true, '2026-12-02T12:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VS1000', 'Vitrine Seca 1000 mm', 'Padaria', 'Vitrines e Estantes', 'RefriRangel', 'Vitrine Seca 1000', 'Novo', null, '100 x 58 x 110 cm', 'Temperatura ambiente • Prateleiras epóxi • Portas deslizantes', 'Vitrine seca RefriRangel (1000 x 580 x 1100 mm) para exposição e conservação de doces, salgados embalados e produtos de panificação em temperatura ambiente. Revestida em chapa branca, prateleiras em pintura epóxi, portas traseiras deslizantes e pés de alumínio ajustáveis.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-VS.webp', true, '2026-12-02T12:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VS1250', 'Vitrine Seca 1250 mm', 'Padaria', 'Vitrines e Estantes', 'RefriRangel', 'Vitrine Seca 1250', 'Novo', null, '125 x 58 x 110 cm', 'Temperatura ambiente • Prateleiras epóxi • Portas deslizantes', 'Vitrine seca RefriRangel (1250 x 580 x 1100 mm) para exposição e conservação de doces, salgados embalados e produtos de panificação em temperatura ambiente. Revestida em chapa branca, prateleiras em pintura epóxi, portas traseiras deslizantes e pés de alumínio ajustáveis.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-VS.webp', true, '2026-12-02T12:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VS1500', 'Vitrine Seca 1500 mm', 'Padaria', 'Vitrines e Estantes', 'RefriRangel', 'Vitrine Seca 1500', 'Novo', null, '150 x 58 x 110 cm', 'Temperatura ambiente • Prateleiras epóxi • Portas deslizantes', 'Vitrine seca RefriRangel (1500 x 580 x 1100 mm) para exposição e conservação de doces, salgados embalados e produtos de panificação em temperatura ambiente. Revestida em chapa branca, prateleiras em pintura epóxi, portas traseiras deslizantes e pés de alumínio ajustáveis.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-VS.webp', true, '2026-12-02T12:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VS1800', 'Vitrine Seca 1800 mm', 'Padaria', 'Vitrines e Estantes', 'RefriRangel', 'Vitrine Seca 1800', 'Novo', null, '180 x 58 x 110 cm', 'Temperatura ambiente • Prateleiras epóxi • Portas deslizantes', 'Vitrine seca RefriRangel (1800 x 580 x 1100 mm) para exposição e conservação de doces, salgados embalados e produtos de panificação em temperatura ambiente. Revestida em chapa branca, prateleiras em pintura epóxi, portas traseiras deslizantes e pés de alumínio ajustáveis.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-VS.webp', true, '2026-12-02T12:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-VS2000', 'Vitrine Seca 2000 mm', 'Padaria', 'Vitrines e Estantes', 'RefriRangel', 'Vitrine Seca 2000', 'Novo', null, '200 x 58 x 110 cm', 'Temperatura ambiente • Prateleiras epóxi • Portas deslizantes', 'Vitrine seca RefriRangel (2000 x 580 x 1100 mm) para exposição e conservação de doces, salgados embalados e produtos de panificação em temperatura ambiente. Revestida em chapa branca, prateleiras em pintura epóxi, portas traseiras deslizantes e pés de alumínio ajustáveis.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-VS.webp', true, '2026-12-02T12:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BP1000', 'Balcão Pop Refrigerado 1000 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Pop 1000', 'Novo', null, '100 x 60 x 110 cm', '262 L • 5° a 15°C • 68 kWh/mês • 1/4 HP', 'Balcão Pop refrigerado RefriRangel (1000 x 600 x 1100 mm) para exposição de bebidas, frios e laticínios em geral. Sistema de refrigeração com placa fria, capacidade de 262 litros, consumo médio de 68 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BP2.webp', true, '2026-12-02T12:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BP1250', 'Balcão Pop Refrigerado 1250 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Pop 1250', 'Novo', null, '125 x 60 x 110 cm', '328 L • 5° a 15°C • 73 kWh/mês • 1/4 HP', 'Balcão Pop refrigerado RefriRangel (1250 x 600 x 1100 mm) para exposição de bebidas, frios e laticínios em geral. Sistema de refrigeração com placa fria, capacidade de 328 litros, consumo médio de 73 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BP2.webp', true, '2026-12-02T12:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BP1500', 'Balcão Pop Refrigerado 1500 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Pop 1500', 'Novo', null, '150 x 60 x 110 cm', '400 L • 5° a 15°C • 88 kWh/mês • 1/4 HP', 'Balcão Pop refrigerado RefriRangel (1500 x 600 x 1100 mm) para exposição de bebidas, frios e laticínios em geral. Sistema de refrigeração com placa fria, capacidade de 400 litros, consumo médio de 88 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BP2.webp', true, '2026-12-02T12:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BP1800', 'Balcão Pop Refrigerado 1800 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Pop 1800', 'Novo', 'Destaque', '180 x 60 x 110 cm', '492 L • 5° a 15°C • 106 kWh/mês • 1/4 HP', 'Balcão Pop refrigerado RefriRangel (1800 x 600 x 1100 mm) para exposição de bebidas, frios e laticínios em geral. Sistema de refrigeração com placa fria, capacidade de 492 litros, consumo médio de 106 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BP.webp', true, '2026-12-02T12:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BP2000', 'Balcão Pop Refrigerado 2000 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Pop 2000', 'Novo', null, '200 x 60 x 110 cm', '550 L • 5° a 15°C • 118 kWh/mês • 1/4 HP', 'Balcão Pop refrigerado RefriRangel (2000 x 600 x 1100 mm) para exposição de bebidas, frios e laticínios em geral. Sistema de refrigeração com placa fria, capacidade de 550 litros, consumo médio de 118 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BP.webp', true, '2026-12-02T12:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-G06P', 'Geladeira Comercial 06 Portas', 'Refrigeração', 'Geladeiras e Pass-Through', 'RefriRangel', 'Geladeira 06 Portas', 'Novo', 'Destaque', '180 x 64 x 190 cm', '6 Portas • 5° a 15°C • 137 kWh/mês • 1/4 HP', 'Geladeira comercial de 6 portas RefriRangel (1800 x 640 x 1900 mm) para resfriamento de alimentos, bebidas e verduras em cozinhas industriais. Revestimento externo em aço brilhante e interno em aço galvanizado, sistema de refrigeração com placa fria, consumo de 137 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-G06P.webp', true, '2026-12-02T12:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-G04P', 'Geladeira Comercial 04 Portas', 'Refrigeração', 'Geladeiras e Pass-Through', 'RefriRangel', 'Geladeira 04 Portas', 'Novo', null, '125 x 64 x 190 cm', '4 Portas • 5° a 15°C • 137 kWh/mês • 1/4 HP', 'Geladeira comercial de 4 portas RefriRangel (1250 x 640 x 1900 mm) para resfriamento de alimentos, bebidas e verduras em cozinhas industriais. Revestimento externo em aço brilhante e interno em aço galvanizado, sistema de refrigeração com placa fria, consumo de 137 kWh/mês e potência de 1/4 HP. Temperatura de trabalho de 5° a 15°C, termostato regulável, pés de alumínio ajustáveis, frequência 60 Hz, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-G04P.webp', true, '2026-12-02T12:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BEC1500', 'Balcão Encosto c/ Cuba 1500 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto c/ Cuba 1500', 'Novo', null, '150 x 63 x 92 cm', '470 L • Com Cuba • 5° a 15°C • 137 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado com cuba embutida RefriRangel (1500 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 470 litros, consumo de 137 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BEC.webp', true, '2026-12-02T12:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BEC1800', 'Balcão Encosto c/ Cuba 1800 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto c/ Cuba 1800', 'Novo', null, '180 x 63 x 92 cm', '570 L • Com Cuba • 5° a 15°C • 164 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado com cuba embutida RefriRangel (1800 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 570 litros, consumo de 164 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BEC.webp', true, '2026-12-02T12:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BEC2000', 'Balcão Encosto c/ Cuba 2000 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto c/ Cuba 2000', 'Novo', null, '200 x 63 x 92 cm', '638 L • Com Cuba • 5° a 15°C • 182 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado com cuba embutida RefriRangel (2000 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 638 litros, consumo de 182 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BEC.webp', true, '2026-12-02T12:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BE1500', 'Balcão Encosto Refrigerado 1500 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto 1500', 'Novo', null, '150 x 63 x 92 cm', '470 L • 5° a 15°C • 137 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado RefriRangel (1500 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 470 litros, consumo de 137 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 2, '/assets/refrirangel/RR-BE.webp', true, '2026-12-02T12:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BE1800', 'Balcão Encosto Refrigerado 1800 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto 1800', 'Novo', null, '180 x 63 x 92 cm', '570 L • 5° a 15°C • 164 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado RefriRangel (1800 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 570 litros, consumo de 164 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BE.webp', true, '2026-12-02T12:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RR-BE2000', 'Balcão Encosto Refrigerado 2000 mm', 'Refrigeração', 'Balcões', 'RefriRangel', 'Balcão Encosto 2000', 'Novo', null, '200 x 63 x 92 cm', '638 L • 5° a 15°C • 182 kWh/mês • 1/4 HP', 'Balcão encosto refrigerado RefriRangel (2000 x 630 x 920 mm) para resfriamento de bebidas e alimentos. Sistema de refrigeração com placa fria, capacidade de 638 litros, consumo de 182 kWh/mês, potência de 1/4 HP e temperatura de trabalho de 5° a 15°C. Termostato regulável, pés de alumínio ajustáveis, disponível em 110 V e 220 V. Produto certificado de acordo com a Portaria nº 148/2022 do INMETRO.', 'Garantia de fábrica', 1, '/assets/refrirangel/RR-BE.webp', true, '2026-12-02T12:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127VPPI', 'Estufa Porta Pizza Individual', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127VPPI', 'Novo', 'Destaque', '41 x 41,5 x 30,5 cm', 'Porta pizza individual • Vidro curvo • Umidificador • 127V/220V', 'Estufa porta pizza individual Supritecs (41 x 41,5 x 30,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-PP1.webp', true, '2026-12-02T12:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V2BPP', 'Estufa 2 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V2BPP', 'Novo', null, '68,5 x 41,5 x 30,5 cm', '2 Bandejas + porta pizza • Vidro curvo • Umidificador • 127V/220V', 'Estufa 2 bandejas com porta pizza Supritecs (68,5 x 41,5 x 30,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-PP2.webp', true, '2026-12-02T12:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V3BPP', 'Estufa 3 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V3BPP', 'Novo', null, '83,5 x 41,5 x 30,5 cm', '3 Bandejas + porta pizza • Vidro curvo • Umidificador • 127V/220V', 'Estufa 3 bandejas com porta pizza Supritecs (83,5 x 41,5 x 30,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-PP3.webp', true, '2026-12-02T12:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V4BPP', 'Estufa 4 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V4BPP', 'Novo', null, '98,5 x 41,5 x 30,5 cm', '4 Bandejas + porta pizza • Vidro curvo • Umidificador • 127V/220V', 'Estufa 4 bandejas com porta pizza Supritecs (98,5 x 41,5 x 30,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-PP4.webp', true, '2026-12-02T12:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCD127V6BPP', 'Estufa Dupla 6 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCD127V6BPP', 'Novo', null, '68,5 x 41,5 x 41,5 cm', '6 Bandejas duplas + porta pizza • Vidro curvo • 127V/220V', 'Estufa dupla 6 bandejas com porta pizza Supritecs (68,5 x 41,5 x 41,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-PP2.webp', true, '2026-12-02T12:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCD127V8BPP', 'Estufa Dupla 8 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCD127V8BPP', 'Novo', null, '83,5 x 41,5 x 41,5 cm', '8 Bandejas duplas + porta pizza • Vidro curvo • 127V/220V', 'Estufa dupla 8 bandejas com porta pizza Supritecs (83,5 x 41,5 x 41,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-PP3.webp', true, '2026-12-02T12:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCD127V10BPP', 'Estufa Dupla 10 Bandejas com Porta Pizza', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCD127V10BPP', 'Novo', null, '98,5 x 41,5 x 41,5 cm', '10 Bandejas duplas + porta pizza • Vidro curvo • 127V/220V', 'Estufa dupla 10 bandejas com porta pizza Supritecs (98,5 x 41,5 x 41,5 cm) em aço inox com vidro curvo temperado e porta pizza em banho-maria. Equipada com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Equipamento certificado de segurança compulsório INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-PP4.webp', true, '2026-12-02T12:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V3B', 'Estufa Vidro sobre Vidro 3 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V3B', 'Novo', 'Destaque', '60 x 40 x 38 cm', '3 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 3 bandejas Supritecs (60 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V4B', 'Estufa Vidro sobre Vidro 4 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V4B', 'Novo', null, '80 x 40 x 38 cm', '4 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 4 bandejas Supritecs (80 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V5B', 'Estufa Vidro sobre Vidro 5 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V5B', 'Novo', null, '100 x 40 x 38 cm', '5 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 5 bandejas Supritecs (100 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V6B', 'Estufa Vidro sobre Vidro 6 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V6B', 'Novo', null, '120 x 40 x 38 cm', '6 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 6 bandejas Supritecs (120 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V7B', 'Estufa Vidro sobre Vidro 7 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V7B', 'Novo', null, '150 x 40 x 38 cm', '7 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 7 bandejas Supritecs (150 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V8B', 'Estufa Vidro sobre Vidro 8 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V8B', 'Novo', null, '180 x 40 x 38 cm', '8 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 8 bandejas Supritecs (180 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSV127V10B', 'Estufa Vidro sobre Vidro 10 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSV127V10B', 'Novo', null, '200 x 40 x 38 cm', '10 Bandejas • Inox escovado • LED • INMETRO • 127V/220V', 'Estufa vidro sobre vidro 10 bandejas Supritecs (200 x 40 x 38 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V6B', 'Estufa Vidro sobre Vidro Dupla 6 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V6B', 'Novo', null, '60 x 40 x 50 cm', '6 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 6 bandejas Supritecs (60 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V8B', 'Estufa Vidro sobre Vidro Dupla 8 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V8B', 'Novo', null, '80 x 40 x 50 cm', '8 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 8 bandejas Supritecs (80 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V10B', 'Estufa Vidro sobre Vidro Dupla 10 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V10B', 'Novo', null, '100 x 40 x 50 cm', '10 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 10 bandejas Supritecs (100 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V12B', 'Estufa Vidro sobre Vidro Dupla 12 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V12B', 'Novo', 'Destaque', '120 x 40 x 50 cm', '12 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 12 bandejas Supritecs (120 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V14B', 'Estufa Vidro sobre Vidro Dupla 14 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V14B', 'Novo', null, '150 x 40 x 50 cm', '14 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 14 bandejas Supritecs (150 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V16B', 'Estufa Vidro sobre Vidro Dupla 16 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V16B', 'Novo', null, '180 x 40 x 50 cm', '16 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 16 bandejas Supritecs (180 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T12:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVSVD127V20B', 'Estufa Vidro sobre Vidro Dupla 20 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVSVD127V20B', 'Novo', null, '200 x 40 x 50 cm', '20 Bandejas duplas • Inox escovado • LED • 127V/220V', 'Estufa vidro sobre vidro dupla 20 bandejas Supritecs (200 x 40 x 50 cm) construída em aço inox escovado com fechamento vidro sobre vidro para ampla visibilidade dos alimentos. Possui resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox para molho e salgado, luminária de LED, fiação revestida com silicone e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-VSV.png', true, '2026-12-02T13:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V2B', 'Estufa em Linha 2 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V2B', 'Novo', null, '37 x 35 x 26,5 cm', '2 Bandejas • Vidro curvo • Umidificador • 127V/220V', 'Estufa em linha 2 bandejas Supritecs (37 x 35 x 26,5 cm) construída em aço inox com vidro curvo temperado para exposição e aquecimento de salgados em padarias, lanchonetes e cafeterias. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 4, '/assets/supritecs/SUP-EL2.webp', true, '2026-12-02T13:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V3B', 'Estufa em Linha 3 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V3B', 'Novo', null, '53,5 x 35 x 26,5 cm', '3 Bandejas • Vidro curvo • Umidificador • 127V/220V', 'Estufa em linha 3 bandejas Supritecs (53,5 x 35 x 26,5 cm) construída em aço inox com vidro curvo temperado para exposição e aquecimento de salgados em padarias, lanchonetes e cafeterias. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-EL3.webp', true, '2026-12-02T13:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V4B', 'Estufa em Linha 4 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V4B', 'Novo', null, '68,5 x 35 x 26,5 cm', '4 Bandejas • Vidro curvo • Umidificador • 127V/220V', 'Estufa em linha 4 bandejas Supritecs (68,5 x 35 x 26,5 cm) construída em aço inox com vidro curvo temperado para exposição e aquecimento de salgados em padarias, lanchonetes e cafeterias. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-EL4.webp', true, '2026-12-02T13:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V5B', 'Estufa em Linha 5 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V5B', 'Novo', null, '83,5 x 35 x 26,5 cm', '5 Bandejas • Vidro curvo • Umidificador • 127V/220V', 'Estufa em linha 5 bandejas Supritecs (83,5 x 35 x 26,5 cm) construída em aço inox com vidro curvo temperado para exposição e aquecimento de salgados em padarias, lanchonetes e cafeterias. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-EL5.webp', true, '2026-12-02T13:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCS127V6B', 'Estufa em Linha 6 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCS127V6B', 'Novo', null, '98,5 x 35 x 26,5 cm', '6 Bandejas • Vidro curvo • Umidificador • 127V/220V', 'Estufa em linha 6 bandejas Supritecs (98,5 x 35 x 26,5 cm) construída em aço inox com vidro curvo temperado para exposição e aquecimento de salgados em padarias, lanchonetes e cafeterias. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-EL6.webp', true, '2026-12-02T13:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCDS127V4B', 'Estufa Dupla 4 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCDS127V4B', 'Novo', null, '37 x 35 x 38 cm', '4 Bandejas duplas • Vidro curvo • Umidificador • 127V/220V', 'Estufa dupla 4 bandejas Supritecs (37 x 35 x 38 cm) com dois níveis de exposição em aço inox e vidro curvo temperado, ideal para estabelecimentos com alto fluxo de salgados. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-ED4.webp', true, '2026-12-02T13:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCDS127V6B', 'Estufa Dupla 6 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCDS127V6B', 'Novo', null, '53,5 x 35 x 38 cm', '6 Bandejas duplas • Vidro curvo • Umidificador • 127V/220V', 'Estufa dupla 6 bandejas Supritecs (53,5 x 35 x 38 cm) com dois níveis de exposição em aço inox e vidro curvo temperado, ideal para estabelecimentos com alto fluxo de salgados. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-ED6.webp', true, '2026-12-02T13:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCDS127V8B', 'Estufa Dupla 8 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCDS127V8B', 'Novo', 'Destaque', '68,5 x 35 x 38 cm', '8 Bandejas duplas • Vidro curvo • Umidificador • 127V/220V', 'Estufa dupla 8 bandejas Supritecs (68,5 x 35 x 38 cm) com dois níveis de exposição em aço inox e vidro curvo temperado, ideal para estabelecimentos com alto fluxo de salgados. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-ED8.webp', true, '2026-12-02T13:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCDS127V10B', 'Estufa Dupla 10 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCDS127V10B', 'Novo', null, '83,5 x 35 x 38 cm', '10 Bandejas duplas • Vidro curvo • Umidificador • 127V/220V', 'Estufa dupla 10 bandejas Supritecs (83,5 x 35 x 38 cm) com dois níveis de exposição em aço inox e vidro curvo temperado, ideal para estabelecimentos com alto fluxo de salgados. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-ED8.webp', true, '2026-12-02T13:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EEVCDS127V12B', 'Estufa Dupla 12 Bandejas', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'EEVCDS127V12B', 'Novo', null, '98,5 x 35 x 38 cm', '12 Bandejas duplas • Vidro curvo • Umidificador • 127V/220V', 'Estufa dupla 12 bandejas Supritecs (98,5 x 35 x 38 cm) com dois níveis de exposição em aço inox e vidro curvo temperado, ideal para estabelecimentos com alto fluxo de salgados. Conta com resistência em aço inox blindada, lâmpada piloto indicadora de aquecimento, bandejas em aço inox, fiação revestida com silicone, umidificador integrado e termostato bimetálico regulável para economia de energia elétrica. Alimentação disponível em 127 V ou 220 V. Segurança compulsória certificada pelo INMETRO (ABNT OCP 0005).', 'Garantia de fábrica', 1, '/assets/supritecs/SUP-ED12.webp', true, '2026-12-02T13:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-FRIT2C', 'Fritadeira Elétrica 2 Cubas', 'Cocção', 'Fritadeiras e Tachos', 'Supritecs', 'Fritadeira 2 Cubas', 'Novo', 'Destaque', 'Sob consulta', '2 Cubas inox • 2 Cestos aramados • Termostato independente', 'Fritadeira elétrica comercial de bancada Supritecs com 2 cubas independentes em aço inoxidável, dois cestos aramados com cabo, lâmpadas piloto indicadoras de aquecimento e termostatos reguláveis individuais para preparo simultâneo de batatas, salgados e empanados em lanchonetes e restaurantes. Disponível em 127 V ou 220 V.', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-FRIT2C.jpg', true, '2026-12-02T13:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-FRIT1C', 'Fritadeira Elétrica 1 Cuba', 'Cocção', 'Fritadeiras e Tachos', 'Supritecs', 'Fritadeira 1 Cuba', 'Novo', null, 'Sob consulta', '1 Cuba inox • Cesto aramado • Termostato regulável', 'Fritadeira elétrica comercial de bancada Supritecs com 1 cuba em aço inoxidável, cesto aramado removível, resistência blindada, lâmpada piloto e termostato regulável até 300°C com guia de temperatura para frituras. Ideal para bares, lanchonetes e cozinhas compactas. Disponível em 127 V ou 220 V.', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-FRIT1C.jpg', true, '2026-12-02T13:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-FRIT357', 'Fritadeira Tacho 3,5 ou 7 Litros', 'Cocção', 'Fritadeiras e Tachos', 'Supritecs', 'Fritadeira 3,5 ou 7 L', 'Novo', null, 'Sob consulta', '3,5 L ou 7 L • Tacho esmaltado • Termostato • Cesto aramado', 'Fritadeira elétrica tipo tacho Supritecs disponível nas capacidades de 3,5 ou 7 litros, com cuba circular esmaltada, cesto em arame estanhado, cabeçote elétrico removível em aço inox, lâmpada piloto e termostato regulável. Indicada para pastéis, churros, salgados e batatas em lanchonetes, feiras e buffets.', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-FRIT357.png', true, '2026-12-02T13:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-CHURR', 'Churrasqueira Vertical a Gás', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Supritecs', 'Churrasqueira Vertical', 'Novo', null, 'Sob consulta', 'Aço inox • Queimador infravermelho • Gás GLP', 'Churrasqueira vertical comercial Supritecs fabricada em aço inoxidável com queimador infravermelho de alta eficiência e conexão lateral para gás. Projetada para assamento uniforme em lanchonetes, restaurantes e estabelecimentos de comida rápida, com estrutura de fácil higienização.', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-CHURR.png', true, '2026-12-02T13:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-SECPAST', 'Secador de Pastel Inox', 'Cocção', 'Estufas e Pass-Through', 'Supritecs', 'Secador de Pastel', 'Novo', null, 'Sob consulta', 'Aço inox • Tela perfurada escorredora de óleo', 'Secador e escorredor de pastel e salgados Supritecs construído em aço inoxidável com tela metálica perfurada para rápido escoamento do excesso de óleo após a fritura. Equipamento higiênico, resistente e indispensável para pastelarias, feiras, lanchonetes e cozinhas industriais.', 'Garantia de fábrica', 4, '/assets/supritecs/SUP-SECPAST.png', true, '2026-12-02T13:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-RECHAUD', 'Rechaud de Mesa Inox', 'Cocção', 'Buffets', 'Supritecs', 'Rechaud de Mesa', 'Novo', null, 'Sob consulta', 'Aço inox • 2 cubas com tampa • Termostato • Lâmpada piloto', 'Rechaud elétrico de mesa Supritecs fabricado em aço inoxidável com duas cubas embutidas com tampas, lâmpada piloto indicadora de aquecimento e termostato regulável para conservação térmica de molhos, recheios, caldos e acompanhamentos em buffets, padarias e restaurantes.', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-RECHAUD.png', true, '2026-12-02T13:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-COPEIRA', 'Copeira em Aço Inox', 'Mobiliário Inox', 'Copeiras', 'Supritecs', 'Copeira Inox', 'Novo', null, 'Sob consulta', 'Aço inox • Grade escorredora • Dreno lateral', 'Copeira escorredora de copos e utensílios Supritecs fabricada em aço inoxidável com superfície gradeada inclinada e dreno lateral para escoamento de água. Ideal para organização de balcões de atendimento em bares, lanchonetes, restaurantes e cafeterias.', 'Garantia de fábrica', 4, '/assets/supritecs/SUP-COPEIRA.png', true, '2026-12-02T13:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-MESAFR', 'Mesa de Frango em Aço Inox', 'Mobiliário Inox', 'Mesas e Bancadas', 'Supritecs', 'Mesa de Frango', 'Novo', null, 'Sob consulta', 'Aço inox • Tampo superior + prateleira inferior', 'Mesa de apoio e preparo para frango Supritecs fabricada em aço inoxidável com tampo superior com bordas de contenção e prateleira inferior para apoio de bandejas e utensílios. Estrutura compacta, resistente e de fácil higienização para açougues, rotisserias e restaurantes.', 'Garantia de fábrica', 3, '/assets/supritecs/SUP-MESAFR.png', true, '2026-12-02T13:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('SUP-MARM', 'Marmiteiro Elétrico Banho-Maria', 'Cocção', 'Buffets', 'Supritecs', 'Marmiteiro Elétrico', 'Novo', null, 'Sob consulta', 'Banho-maria elétrico • Cuba inox • Cavalete tubular', 'Marmiteiro elétrico em sistema banho-maria Supritecs com cuba superior em aço inoxidável, caixa de comando lateral com cabo de energia e cavalete tubular de apoio. Ideal para aquecimento uniforme de marmitas em refeitórios, empresas, obras e cozinhas coletivas.', 'Garantia de fábrica', 2, '/assets/supritecs/SUP-MARM.png', true, '2026-12-02T13:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-THUNDER-CT', 'Balança Thunder com Torre 32 kg', 'Balanças', 'Comerciais', 'UPX Solution', 'Thunder com Torre', 'Novo', 'Destaque', '38 x 29,5 x 18 cm', '32 kg • 2g/5g/10g • 10.000 itens • USB/Ethernet/Wi-Fi • INMETRO', 'Balança computadora etiquetadora UPX Thunder com torre (indicada para balcões fechados ou baixos), capacidade de 32 kg (divisão de 2 g até 8 kg, 5 g até 20 kg e 10 g até 32 kg). Duplo display gráfico de alta resolução com exibição de fotos dos produtos, teclado de botão individual com inclinação regulável, memória para 10.000 produtos (tabela nutricional RDC 429/IN 75, receitas, lote, glaciados, tara predeterminada e até 12 vendedores). Impressor térmico de etiquetas autoadesivas (30 a 60 mm x 40 a 120 mm), prato inox 380 x 295 x 20 mm, peso 7 kg, 127/220 VAC 50/60 Hz, 30 W, USB/Ethernet/Wi-Fi, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-THUNDER-CT.png', true, '2026-12-02T13:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-THUNDER-ST', 'Balança Thunder sem Torre 32 kg', 'Balanças', 'Comerciais', 'UPX Solution', 'Thunder sem Torre', 'Novo', null, '38 x 29,5 x 18 cm', '32 kg • 2g/5g/10g • 10.000 itens • Display ajustável • INMETRO', 'Balança computadora etiquetadora UPX Thunder sem torre (indicada para balcões abertos ou altos), com display do cliente com ajuste de inclinação. Capacidade de 32 kg (divisão de 2 g até 8 kg, 5 g até 20 kg e 10 g até 32 kg), duplo display gráfico de alta resolução, memória para 10.000 produtos compatível com RDC 429 e IN 75, impressor térmico de etiquetas (30 a 60 mm x 40 a 120 mm), prato inox 380 x 295 x 20 mm, estrutura em alumínio injetado e ABS, USB/Ethernet/Wi-Fi, 127/220 VAC, 30 W, peso 7 kg, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-THUNDER-ST.png', true, '2026-12-02T13:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-THUNDER-II', 'Balança Thunder II Cloud 32 kg', 'Balanças', 'Comerciais', 'UPX Solution', 'Thunder II', 'Novo', 'Lançamento', '39 x 50 x 14,5 cm', '32 kg • Nuvem/Web • 10.000 itens • Wi-Fi/Ethernet/USB • INMETRO', 'Balança computadora etiquetadora UPX Thunder II com conexão direta ao banco de dados em nuvem (Cloud-X), cadastro e gestão via WEB e aplicativo Android/iOS. Capacidade de 32 kg (divisão de 2 g até 8 kg, 5 g até 20 kg e 10 g até 32 kg), duplo display gráfico de alta resolução com exibição de imagens e vídeos promocionais, teclado de membrana resistente, memória para 10.000 produtos compatível com RDC 429/IN 75. Impressor térmico de etiquetas (gap e contínua, 30 a 60 mm x 40 a 120 mm), prato inox 390 x 285 x 20 mm, torre de 530 mm, peso 7,5 kg, 127/220 VAC 50/60 Hz, 30 W, USB/Ethernet/Wi-Fi, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-THUNDER-II.png', true, '2026-12-02T13:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-TABELA-DIG', 'Tabela Digital de Preços UPX', 'Automação', 'Tabelas Digitais', 'UPX Solution', 'Tabela Digital', 'Novo', null, 'Sob consulta', 'Atualização automática • Fotos e vídeos • Ethernet/Wi-Fi', 'Tabela Digital de Preços UPX para açougues, hortifrutis, padarias e supermercados. Exibe preços com letras grandes e destacadas e permite intercalar fotos e vídeos promocionais na mesma tela ou em telas separadas. Atualização automática de valores sem intervenção humana e conexão prática via Ethernet cabo e Wi-Fi.', 'Garantia 12 meses', 2, '/assets/upx/UPX-TABELA-DIG.png', true, '2026-12-02T13:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-EA15', 'Balança Computadora EA-15 (15 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'EA-15', 'Novo', null, '30,5 x 30 x 12,3 cm', '15 kg • Visor duplo LED • Bateria 90 h • 110/220V • INMETRO', 'Balança computadora UPX EA-15 com capacidade de 15 kg (divisão de 2 g até 6 kg e 5 g até 15 kg). Visor duplo LED (operador e cliente), prato 300 x 230 mm, bateria com autonomia de até 90 horas, recursos de constante e tara, alimentação 110/220 V automática, blister de proteção, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 4, '/assets/upx/UPX-EA15.png', true, '2026-12-02T13:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-EA20', 'Balança Computadora EA-20 (20 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'EA-20', 'Novo', null, '30,5 x 31 x 12,3 cm', '20 kg • Visor duplo LED • Bateria 100 h • Serial/TTL • INMETRO', 'Balança computadora UPX EA-20 com capacidade de 20 kg (divisão de 2 g até 8 kg e 5 g até 20 kg). Visor duplo LED (operador e cliente), prato 310 x 230 mm (opcional prato bandeja), bateria de até 100 horas substituível sem rompimento do lacre, interface TTL/Serial compatível com os principais protocolos do mercado, recursos de constante e tara, 110/220 V automático, blister de proteção, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 4, '/assets/upx/UPX-EA20.png', true, '2026-12-02T13:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-EA32', 'Balança Computadora EA-32 (32 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'EA-32', 'Novo', 'Destaque', '35 x 33,5 x 11 cm', '32 kg (div. 5 g) • Visor duplo LCD • Bateria 140 h • RS232 • INMETRO', 'Balança computadora UPX EA-32 com capacidade de 32 kg e divisão de 5 g. Visor duplo LCD iluminado (operador e cliente), prato 335 x 225 mm (opcional prato bandeja), bateria com autonomia de até 140 horas substituível sem rompimento do lacre, interface Serial RS232 nativa, constante, tara e memória de preços, 110/220 V automático, blister de proteção, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-EA32.png', true, '2026-12-02T13:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-ACQUA', 'Balança Computadora Acqua (15/30 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'ACQUA', 'Novo', null, '31 x 34 x 13 cm', '15 ou 30 kg • Visor duplo LCD • Bateria 200 h • Prato inox • INMETRO', 'Balança computadora UPX Acqua disponível nas versões de 15 kg (2 g até 6 kg / 5 g até 15 kg) ou 30 kg (5 g até 15 kg / 10 g até 30 kg). Visor duplo LCD iluminado (operador e cliente), prato em aço inox 293 x 210 mm, bateria de até 200 horas substituível sem rompimento do lacre, interface TTL/Serial, constante e tara, 110/220 V automático, blister de proteção, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-ACQUA.png', true, '2026-12-02T13:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-WINDD3', 'Balança Computadora Wind D3 (32 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'Wind D3', 'Novo', 'Destaque', '34,4 x 36,6 x 10,8 cm', '32 kg • 2g/5g/10g • Bateria 200 h • RS232 • Prato inox • INMETRO', 'Balança computadora UPX Wind D3 com capacidade de 32 kg (divisão de 2 g até 8 kg, 5 g até 20 kg e 10 g até 32 kg). Visor duplo LCD iluminado (operador e cliente), prato em aço inox 340 x 270 mm, bateria de até 200 horas substituível sem rompimento do lacre, interface Serial RS232 nativa, recursos de constante, tara e impressão, 110/220 V automático, blister de proteção, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 4, '/assets/upx/UPX-WINDD3.png', true, '2026-12-02T13:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-WINDD3P', 'Balança Pesadora Wind D3 P (32 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'Wind D3 P', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • Pesadora • Bateria 200 h • RS232 • Prato inox • INMETRO', 'Balança pesadora UPX Wind D3 P com capacidade de 32 kg (divisão de 2 g até 8 kg, 5 g até 20 kg e 10 g até 32 kg). Visor duplo LCD iluminado, prato em aço inox 340 x 270 mm, bateria com autonomia de até 200 horas substituível sem rompimento do lacre, interface Serial RS232 nativa, recursos de constante, tara e impressão, 110/220 V automático, blister de proteção, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-WINDD3P.png', true, '2026-12-02T13:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-WINDD3C', 'Balança Contadora Wind D3 C (32 kg)', 'Balanças', 'Comerciais', 'UPX Solution', 'Wind D3 C', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • Função contadora • Bateria 200 h • RS232 • INMETRO', 'Balança contadora UPX Wind D3 C com capacidade de 32 kg (2 g até 8 kg / 5 g até 20 kg / 10 g até 32 kg). Recursos de peso, peso médio por peça e função contadora, além de constante, tara e impressão (impressoras opcionais). Visor duplo LCD iluminado, prato inox 340 x 270 mm, bateria de até 200 horas substituível sem rompimento do lacre, interface Serial RS232 nativa, 110/220 V automático, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-WINDD3C.png', true, '2026-12-02T13:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEUL-PAD', 'Balança Blue UL Padaria Dobrável (30/60 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue UL Padaria Dobrável', 'Novo', null, '30 x 34 x 41 cm', '30 ou 60 kg • Coluna dobrável • Inox • Bateria 140 h • INMETRO', 'Balança UPX Blue UL Padaria Dobrável com plataforma em aço inox 300 x 340 mm e coluna dobrável de 41 cm de altura. Versões de 30 kg (5 g até 15 kg / 10 g até 30 kg) e 60 kg (10 g até 30 kg / 20 g até 60 kg). Bateria recarregável de até 140 horas substituível sem rompimento do lacre, alimentação 110/220 V, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-BLUEUL-PAD.png', true, '2026-12-02T13:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEONE-PAD', 'Balança Blue One Premium Padaria (30/60 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue One Premium Padaria', 'Novo', null, '27 x 34 cm (plataforma)', '30 ou 60 kg • Estrutura premium • Inox • USB • Bateria 140 h', 'Balança UPX Blue One Premium Padaria com plataforma em aço inox 270 x 340 mm e estrutura inferior e superior premium de maior resistência. Versões de 30 kg (5 g/10 g) e 60 kg (10 g/20 g), amplo display LCD com backlight, saída USB, bateria recarregável de até 140 horas substituível sem rompimento do lacre, alimentação 110/220 V, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEONE-PAD.png', true, '2026-12-02T13:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEUL', 'Balança Industrial Blue UL (60/150/300 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue UL', 'Novo', null, '40 x 50 / 45 x 60 cm', '60, 150 ou 300 kg • Inox • Coluna dobrável/sem coluna • INMETRO', 'Balança industrial UPX Blue UL com área de pesagem em aço inox, disponível com coluna dobrável ou sem coluna. Capacidades de 60 kg (10 g/20 g), 150 kg (20 g/50 g) e 300 kg (50 g/100 g), plataformas 400 x 500 mm ou 450 x 600 mm. Bateria recarregável de até 140 horas substituível sem rompimento do lacre, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEUL.png', true, '2026-12-02T13:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEONE', 'Balança Industrial Blue One (150/300 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue One', 'Novo', null, '44 x 60 cm (plataforma)', '150 ou 300 kg • Inox • USB • Bateria 140 h • INMETRO', 'Balança industrial UPX Blue One com área de pesagem em aço inox (440 x 600 mm), versões com e sem coluna, capacidades de 150 kg (5 g/50 g) ou 300 kg (50 g/100 g). Amplo display LCD com backlight, saída USB, bateria recarregável de até 140 horas substituível sem rompimento do lacre, alimentação 110/220 V, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEONE.png', true, '2026-12-02T13:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEONE-PREM', 'Balança Industrial Blue One Premium (6 a 300 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue One Premium', 'Novo', null, '20 x 25 até 44 x 60 cm', '6 a 300 kg • Inox 1,2 mm • USB • Estrutura reforçada • INMETRO', 'Balança industrial UPX Blue One Premium com área de pesagem em aço inox de até 1,2 mm, estrutura inferior e superior reforçada (opcional estrutura em aço inox) e versões com e sem coluna. Capacidades de 6, 15, 30, 60, 150 e 300 kg em plataformas de 200 x 250 mm a 440 x 600 mm. Amplo display LCD com backlight, saída USB, bateria recarregável de até 140 horas, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEONE-PREM.png', true, '2026-12-02T13:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEONE-600', 'Balança Industrial Blue One 600 / Premium 600', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue One 600', 'Novo', null, '60 x 80 cm (coluna 73 cm)', '600 kg • 100 g/200 g • Aço carbono ou inox • Bateria 140 h', 'Balança industrial UPX Blue One 600 (cobertura em chapa xadrez em aço carbono) e Blue One Premium 600 (cobertura em aço inox), capacidade de 600 kg (divisão de 100 g até 300 kg e 200 g até 600 kg). Plataforma 600 x 800 mm, coluna inox de 730 mm (versões com e sem torre fixa), função tara, célula de carga em alumínio (resistência 1,5x), pés reguláveis, bateria recarregável de até 140 horas, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 1, '/assets/upx/UPX-BLUEONE-600.png', true, '2026-12-02T13:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEUL-MOVEL', 'Balança Industrial Blue UL Móvel (150/300 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue UL Móvel', 'Novo', null, '50 x 40 / 60 x 45 cm', '150 ou 300 kg • 4 rodízios ferro • Coluna dobrável • INMETRO', 'Balança industrial móvel UPX Blue UL Móvel com quatro rodízios em ferro e empurrador de 410 x 130 mm. Versões de 150 kg (plataforma 500 x 400 mm, coluna dobrável 850 mm) e 300 kg (plataforma 600 x 450 mm, coluna dobrável 960 mm). Amplo display LCD com backlight, bateria recarregável de até 140 horas substituível sem rompimento do lacre, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEUL-MOVEL.png', true, '2026-12-02T13:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEONE-PMOVEL', 'Balança Industrial Blue One Premium Móvel', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Blue One Premium Móvel', 'Novo', null, '44 x 60 cm (plataforma)', '150 ou 300 kg • Rodízios 100 mm • Suporte ensacamento • USB', 'Balança industrial UPX Blue One Premium Móvel com quatro rodízios de 100 mm em polipropileno NPP (65 shore, -20°C a +70°C), manoplas emborrachadas e suporte para ensacamento. Área de pesagem em aço inox de até 1,2 mm (440 x 600 mm), capacidades de 150 kg (20 g/50 g) ou 300 kg (50 g/100 g), amplo display LCD com backlight, saída USB, bateria recarregável de até 140 horas, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEONE-PMOVEL.png', true, '2026-12-02T13:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-SLIM-X1', 'Balança Industrial Slim X1 (6 a 600 kg)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Slim X1', 'Novo', null, '20 x 25 até 60 x 80 cm', '6 a 600 kg • Indicador IDX 10.000 • Contadora • RS-232C • INMETRO', 'Balança industrial UPX Slim X1 equipada com indicador de peso IDX 10.000. Possui função contadora, função sobra e falta com aviso sonoro e luminoso, interface RS-232C, bateria recarregável e alimentação 110/220 V. Disponível de 6 kg a 600 kg em plataformas de 200 x 250 mm a 600 x 800 mm (opções sem torre ou torre dobrável). Opcionais: USB para impressor, Bluetooth e RS485. Garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-SLIM-X1.png', true, '2026-12-02T13:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-SLIM-X4', 'Balança Plataforma Slim X4 (1 a 3 t)', 'Balanças', 'Industriais e de Plataforma', 'UPX Solution', 'Slim X4', 'Novo', null, '120 x 120 até 150 x 150 cm', '1 a 3 toneladas • Aço carbono ou inox • IDX 10.000 • RS232', 'Balança industrial de piso UPX Slim X4 com indicador IDX 10.000, disponível em aço carbono ou aço inox nas dimensões de 1,2 x 1,2 m até 1,5 x 1,5 m e capacidades de 1 tonelada até 3 toneladas. Conta com recurso de contagem, cortes programáveis para dosagem/conferência de peso, saída para alarme luminoso, interface RS232 e Loop 20mA (display remoto). Garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 1, '/assets/upx/UPX-SLIM-X4.png', true, '2026-12-02T13:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-REST-EA20', 'Combo Restaurante EA-20', 'Automação', 'Combos', 'UPX Solution', 'Combo Restaurante EA-20', 'Novo', null, '30,5 x 31 x 12,3 cm', '20 kg • Impressão de comanda • Código de barras • Buffet Livre', 'Combo Restaurante UPX com balança computadora EA-20 (20 kg, divisão 2 g/5 g) e impressora térmica de comandas. Emite comanda personalizável com peso, preço por kg, total a pagar, código de barras e logomarca do estabelecimento, com opção Buffet Livre. Garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-REST-EA20.png', true, '2026-12-02T13:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-REST-EA32', 'Combo Restaurante EA-32', 'Automação', 'Combos', 'UPX Solution', 'Combo Restaurante EA-32', 'Novo', null, '35 x 33,5 x 11 cm', '32 kg (div. 5 g) • Comanda térmica • Código de barras • Buffet Livre', 'Combo Restaurante UPX com balança computadora EA-32 (32 kg, divisão 5 g) e impressora térmica de comandas. Emite comanda personalizável com peso, preço por kg, total a pagar, código de barras e logomarca do estabelecimento, com opção Buffet Livre. Garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-REST-EA32.png', true, '2026-12-02T13:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-REST-WD3', 'Combo Restaurante Wind D3', 'Automação', 'Combos', 'UPX Solution', 'Combo Restaurante Wind D3', 'Novo', 'Destaque', '34,4 x 36,6 x 10,8 cm', '32 kg • Comanda térmica • Logomarca • Buffet Livre • INMETRO', 'Combo Restaurante UPX com balança computadora Wind D3 (32 kg, divisão 2 g/5 g/10 g) e impressora térmica de comandas. Imprime comanda personalizável com peso, preço por kg, total a pagar, código de barras e logomarca do restaurante, com opção Buffet Livre. Garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-REST-WD3.png', true, '2026-12-02T13:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-EA32-SIMP', 'Combo EA-32 Simples', 'Automação', 'Combos', 'UPX Solution', 'Combo EA-32 Simples', 'Novo', null, '35 x 33,5 x 11 cm', '32 kg (div. 5 g) • Etiqueta com código de barras • 110/220V', 'Combo UPX EA-32 Simples reunindo balança computadora EA-32 (32 kg, divisão 5 g) e impressora térmica de etiquetas. Imprime peso, preço do quilo, total a pagar e código de barras. Alimentação 110/220 V automática, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-EA32-SIMP.png', true, '2026-12-02T13:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-WD3-SIMP', 'Combo Wind D3 Simples', 'Automação', 'Combos', 'UPX Solution', 'Combo Wind D3 Simples', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • 2g/5g/10g • Etiqueta c/ código de barras • 110/220V', 'Combo UPX Wind D3 Simples com balança Wind D3 (32 kg, 2 g/5 g/10 g) e impressora térmica de etiquetas. Imprime peso, preço por kg, total a pagar e código de barras. Alimentação 110/220 V automática, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-WD3-SIMP.png', true, '2026-12-02T13:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-WIND-SUPER', 'Combo Wind Super', 'Automação', 'Combos', 'UPX Solution', 'Combo Wind Super', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • Memória 500 itens • Validade e código de barras • USB', 'Combo UPX Wind Super com balança Wind D3 (32 kg) e impressora de etiquetas. Memória para até 500 itens com data de validade e código de barras, transmissão de cadastro via cabo USB, alimentação 110/220 V automática, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-WIND-SUPER.png', true, '2026-12-02T13:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-WIND-MEGA', 'Combo Wind Mega', 'Automação', 'Combos', 'UPX Solution', 'Combo Wind Mega', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • 3.000 itens • RDC 429 • Wi-Fi ou Cabo • 30+ etiquetas', 'Combo UPX Wind Mega com balança Wind D3 (32 kg) e impressora de etiquetas. Memória para até 3.000 itens, alteração de preços direto na balança, mais de 30 modelos de etiquetas ou formulário contínuo, código de barras, receitas, venda de drenados e tabela nutricional ANVISA RDC 429 (RDC 359/360). Versões com comunicação Wi-Fi ou Cabo, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-WIND-MEGA.png', true, '2026-12-02T13:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-WD3R-WIFI', 'Combo Wind D3R WiFi', 'Automação', 'Combos', 'UPX Solution', 'Combo Wind D3R WiFi', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • 10.000 itens • RDC 429 • Ethernet/Wi-Fi • INMETRO', 'Combo UPX Wind D3R WiFi com balança Wind D3 (32 kg) e impressora de etiquetas para venda direta e pré-embalagem. Memória para até 10.000 itens, codificação de 6 dígitos, mais de 30 modelos de etiquetas ou formulário contínuo, tabela nutricional conforme RDC 429, venda por peso ou unidade e drenados, comunicação Ethernet ou Wi-Fi. Garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-WD3R-WIFI.png', true, '2026-12-02T13:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-MEGA-RIBBON', 'Combo Mega Ribbon', 'Automação', 'Combos', 'UPX Solution', 'Combo Mega Ribbon', 'Novo', null, '34,4 x 36,6 x 10,8 cm', '32 kg • 3.000 itens • Etiqueta p/ congelados • Wi-Fi/Cabo', 'Combo UPX Mega Ribbon com balança Wind D3 (32 kg) e impressora térmica com ribbon ideal para impressão de etiquetas para congelados. Memória para até 3.000 itens, mais de 30 modelos de etiquetas, tabela nutricional RDC 429, venda de drenados e comunicação Wi-Fi ou Cabo. Garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-MEGA-RIBBON.png', true, '2026-12-02T13:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-BLUEONE', 'Combo Blue One (150/300 kg)', 'Automação', 'Combos', 'UPX Solution', 'Combo Blue One', 'Novo', null, '44 x 60 cm (plataforma)', '150 ou 300 kg • Imprime bruto/tara/líquido • 110/220V • INMETRO', 'Combo industrial UPX Blue One (150 kg ou 300 kg, plataforma inox 440 x 600 mm) integrado com impressora térmica de etiquetas. Imprime peso bruto, tara e peso líquido, com alimentação 110/220 V automática, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-BLUEONE.png', true, '2026-12-02T13:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CMB-SLIM', 'Combo Slim com App Android', 'Automação', 'Combos', 'UPX Solution', 'Combo Slim', 'Novo', null, 'Diversas plataformas Slim', 'Até 1.000 produtos • 10 modelos etiqueta • App Android • 110/220V', 'Combo UPX Slim com cadastro de até 1.000 produtos, 10 modelos de etiquetas editáveis manualmente e acompanhamento de pesagens diretamente pelo App para celular Android. Disponível em todas as capacidades e tamanhos de plataforma da Linha Slim, alimentação 110/220 V, garantia de 12 meses e homologação INMETRO (modo precificação apenas para pré-impressão em autoatendimento).', 'Garantia 12 meses', 2, '/assets/upx/UPX-CMB-SLIM.png', true, '2026-12-02T13:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-CHECKOUT-R7', 'Balança Checkout R7 (32 kg)', 'Automação', 'Checkout e Indicadores', 'UPX Solution', 'CHECKOUT R7', 'Novo', null, '33,7 x 29,2 x 7 cm', '32 kg (div. 5 g) • Visor duplo LCD • Serial e USB • INMETRO', 'Balança para checkout UPX R7 com capacidade de 32 kg (divisão de 5 g). Visor duplo LCD iluminado (operador e cliente), prato 329 x 279 mm, interface de comunicação serial e USB, conector prático entre indicador e plataforma, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-CHECKOUT-R7.png', true, '2026-12-02T13:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-SELF-CHECKOUT', 'Balança Self Checkout', 'Automação', 'Checkout e Indicadores', 'UPX Solution', 'Self CHECKOUT', 'Novo', null, '27,9 x 32,9 / 60 x 30 / 50 x 50 cm', '32, 50 ou 100 kg • Display torre LCD • RS-232C e USB 2,5 m', 'Balança UPX Self Checkout compacta projetada para terminais de autoatendimento. Display de cristal líquido (LCD) em torre de fácil leitura, saída serial RS-232C e USB (cabo de 2,5 metros). Capacidades de 32 kg x 5 g, 50 kg x 5 g ou 100 kg x 10 g em plataformas de 279 x 329 mm, 600 x 300 mm ou 500 x 500 mm (opcional prato inox).', 'Garantia 12 meses', 2, '/assets/upx/UPX-SELF-CHECKOUT.png', true, '2026-12-02T13:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-IDX-10000', 'Indicador de Peso IDX 10.000', 'Automação', 'Checkout e Indicadores', 'UPX Solution', 'IDX 10.000', 'Novo', null, 'Sob consulta', '10.000 divisões • Contadora • RS-232C • Bateria 6V/4Ah • INMETRO', 'Indicador de peso digital UPX IDX 10.000 com 10.000 divisões e certificação INMETRO pesadora e contadora. Teclado numérico, luz de fundo de 3 cores, memorização de tara e peso pré-definidos, modo sobra e falta, armazenamento de pesos unitários, RS-232C, saída para alarme luminoso/relé (DC 12 V), bateria recarregável 6 V/4 Ah e aplicativo de apoio. Opcionais: USB para impressor, Bluetooth e RS485. Garantia de 12 meses.', 'Garantia 12 meses', 3, '/assets/upx/UPX-IDX-10000.png', true, '2026-12-02T13:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-UBR01', 'Leitor de Código de Barras UBR 01', 'Automação', 'Impressoras e Leitores', 'UPX Solution', 'UBR 01', 'Novo', null, '115 mm (simbologias)', 'Hands-free • Leitura 1D e 2D • USB e RS232 • Multi-OS', 'Leitor de código de barras de mesa hands-free UPX UBR 01 com leitura de códigos 1D e 2D em alta velocidade e botão para alternar leitura exclusiva 1D. Compatível com Linux, Android, Windows e Mac. LED indicador bicolor (vermelho/azul), prompts sonoros com três tons, interface USB e RS232, garantia de 12 meses e certificação INMETRO.', 'Garantia 12 meses', 4, '/assets/upx/UPX-UBR01.png', true, '2026-12-02T13:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-SPRINTER-PLUS', 'Impressora Térmica S Printer Plus', 'Automação', 'Impressoras e Leitores', 'UPX Solution', 'S PRINTER Plus', 'Novo', null, 'Largura impressão 20 a 82 mm', '203 DPI • Etiqueta/Contínuo • RS-232/USB/Ethernet • 110/220V', 'Impressora térmica UPX S Printer Plus com resolução de 203 DPI para papel contínuo e etiqueta térmica autoadesiva com largura de impressão de 20 a 82 mm. Acompanha software de edição de etiquetas, compatível com Windows e Linux, interfaces serial RS-232, USB e Ethernet, alimentação 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-SPRINTER-PLUS.png', true, '2026-12-02T13:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-PRINTER-R', 'Impressora Térmica Printer R', 'Automação', 'Impressoras e Leitores', 'UPX Solution', 'PRINTER R', 'Novo', null, 'Largura impressão 80 mm', '203 DPI • Bobina 80 mm • RS-232/USB • 110/220V • INMETRO', 'Impressora térmica UPX Printer R com resolução de 203 DPI para papel contínuo e etiqueta térmica autoadesiva (largura de impressão 80 mm). Acompanha software de edição de etiquetas, compatível com Windows e Linux, interfaces serial RS-232 e USB, alimentação 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 3, '/assets/upx/UPX-PRINTER-R.png', true, '2026-12-02T13:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-TERMO-RIBBON', 'Impressora Térmica Termo Ribbon', 'Automação', 'Impressoras e Leitores', 'UPX Solution', 'Termo Ribbon', 'Novo', null, 'Impressão até 104 x 250 mm', '203 DPI • Ribbon • RS-232/USB/Ethernet • 110/220V • INMETRO', 'Impressora térmica com ribbon UPX Termo Ribbon (203 DPI), ideal para etiquetas contínuas, gap, papel dobrado e etiqueta preta. Largura máxima de impressão de 104 mm e comprimento máximo de 250 mm. Acompanha software para edição de etiquetas, compatível com Windows e Linux, interfaces RS-232, USB e Ethernet, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-TERMO-RIBBON.png', true, '2026-12-02T13:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-LASER-300', 'Fatiador de Frios Laser 300', 'Preparação', 'Fatiadores de Frios', 'UPX Solution', 'Laser 300', 'Novo', 'Destaque', 'Lâmina 300 mm', 'Manual • NR-12 • 1/3 HP • 220 RPM • 1 a 5 mm • 110/220V', 'Fatiador de frios manual UPX Laser 300 com acabamento em alumínio anodizado, lâmina em aço inox de 300 mm, motor de 1/3 HP (220 rotações por minuto) e regulagem de corte de 1 mm a 5 mm. Atende às normas de segurança NR-12, alimentação 110/220 V com chave seletora, certificado INMETRO 218.069/21 (Portaria 371/2009) e garantia de 6 meses.', 'Garantia 6 meses', 2, '/assets/upx/UPX-LASER-300.png', true, '2026-12-02T13:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-LASER-300B', 'Fatiador de Frios Laser 300B', 'Preparação', 'Fatiadores de Frios', 'UPX Solution', 'Laser 300B', 'Novo', null, 'Lâmina 300 mm', 'Manual • Manoplas baquelite • NR-12 • 1/3 HP • 110/220V', 'Fatiador de frios manual UPX Laser 300B com acabamento em alumínio anodizado, manoplas em baquelite, lâmina em aço inox de 300 mm, motor de 1/3 HP (220 rpm) e regulagem de corte de 1 mm a 5 mm. Dentro das normas NR-12, alimentação 110/220 V com chave seletora, certificado INMETRO 218.069/21 (Portaria 371/2009) e garantia de 6 meses.', 'Garantia 6 meses', 2, '/assets/upx/UPX-LASER-300B.png', true, '2026-12-02T14:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BRUTUS', 'Fatiador de Frios Automático Brutus', 'Preparação', 'Fatiadores de Frios', 'UPX Solution', 'Brutus', 'Novo', 'Destaque', 'Lâmina 300 mm', 'Automático/Semi • 53 fatias/min • 2 motores 1/3 HP • 220V • NR-12', 'Fatiador de frios profissional UPX Brutus com opção de movimento automático ou semiautomático na mesma máquina. Acabamento em alumínio anodizado, lâmina inox de 300 mm, velocidade de até 53 fatias por minuto, dois motores de 1/3 HP e abertura de corte de 1 mm a 5 mm. Alimentação 220 V, normas NR-12, certificado INMETRO 218.020/2023 (Portaria 371/2009) e garantia de 6 meses.', 'Garantia 6 meses', 1, '/assets/upx/UPX-BRUTUS.png', true, '2026-12-02T14:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEUL-PERS', 'Balança Antropométrica Blue UL Personal (300 kg)', 'Balanças', 'Médicas e Antropométricas', 'UPX Solution', 'Blue UL Personal', 'Novo', null, '34 x 40 cm (plataforma)', '300 kg • 50 g/100 g • Pintura branca • Bateria 140 h • INMETRO', 'Balança médica UPX Blue UL Personal disponível nas versões antropométrica (com régua) e sem régua. Capacidade de 300 kg (divisão de 50 g até 150 kg e 100 g até 300 kg), plataforma 340 x 400 mm com tapete antiderrapante, pintura premium branca, pés antiderrapantes, display LCD com backlight, bateria recarregável de até 140 horas substituível sem rompimento do lacre, 110/220 V, garantia de 12 meses e INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEUL-PERS.png', true, '2026-12-02T14:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('UPX-BLUEUL-PREM', 'Balança Médica Blue UL Premium (300 kg)', 'Balanças', 'Médicas e Antropométricas', 'UPX Solution', 'Blue UL Premium', 'Novo', null, '34 x 40 cm (plataforma)', '300 kg • 50 g/100 g • Micro USB • Bateria 140 h • INMETRO', 'Balança médica UPX Blue UL Premium com plataforma customizada para consultório médico (340 x 400 mm), pintura premium branca e pés antiderrapantes. Capacidade de 300 kg (50 g até 150 kg / 100 g até 300 kg), amplo display LCD com backlight, saída Micro USB, bateria recarregável de até 140 horas substituível sem rompimento do lacre, 110/220 V, garantia de 12 meses e homologação INMETRO.', 'Garantia 12 meses', 2, '/assets/upx/UPX-BLUEUL-PREM.png', true, '2026-12-02T14:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-002', 'Expositor Vertical Visacooler 110 litros RF-002', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-002', 'Novo', null, '49 x 51 x 84 cm', '110 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Visacooler Frilux, modelo RF-002. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 110 litros
Frente: 490 mm
Lateral: 510 mm
Altura: 840 mm
Temperatura: +2 a +8 °C
Consumo: 185 kWh/mês
Peso: 30 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf002.webp', true, '2026-12-02T14:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-003', 'Expositor Vertical Visacooler 300 litros RF-003', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-003', 'Novo', null, '50 x 66,3 x 188 cm', '300 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Visacooler Frilux, modelo RF-003. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 300 litros
Frente: 500 mm
Lateral: 663 mm
Altura: 1880 mm
Temperatura: +2 a +8 °C
Consumo: 185 kWh/mês
Peso: 60 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf003.webp', true, '2026-12-02T14:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-004', 'Expositor Vertical Visacooler 410 litros RF-004', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-004', 'Novo', null, '66 x 66 x 185 cm', '410 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Visacooler Frilux, modelo RF-004. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 410 litros
Frente: 660 mm
Lateral: 660 mm
Altura: 1850 mm
Temperatura: +2 a +8 °C
Consumo: 191 kWh/mês
Peso: 85 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf004.webp', true, '2026-12-02T14:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-005', 'Expositor Vertical Visacooler 570 litros RF-005', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-005', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Visacooler Frilux, modelo RF-005. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: +2 a +8 °C
Consumo: 199 kWh/mês
Peso: 80 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf005.webp', true, '2026-12-02T14:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-006', 'Expositor Vertical Linha Suprema 1200 litros RF-006', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-006', 'Novo', null, '132 x 76 x 200 cm', '1200 litros • 0 a +8 °C • 220 V', 'Expositor Vertical Linha Suprema Frilux, modelo RF-006. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Controlador digital de série. Opcional: vidro lateral duplo. Disponível somente em 220 V.

Capacidade: 1200 litros
Frente: 1320 mm
Lateral: 760 mm
Altura: 2000 mm
Temperatura: 0 a +8 °C
Consumo: 350 kWh/mês
Peso: 185 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf006.webp', true, '2026-12-02T14:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-007', 'Expositor Vertical Linha Suprema 1800 litros RF-007', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-007', 'Novo', null, '200 x 76 x 200 cm', '1800 litros • 0 a +8 °C • 220 V', 'Expositor Vertical Linha Suprema Frilux, modelo RF-007. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Controlador digital de série. Opcional: vidro lateral duplo. Disponível somente em 220 V.

Capacidade: 1800 litros
Frente: 2000 mm
Lateral: 760 mm
Altura: 2000 mm
Temperatura: 0 a +8 °C
Consumo: 385 kWh/mês
Peso: 199 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf007.webp', true, '2026-12-02T14:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-008', 'Expositor Vertical Linha Suprema 2400 litros RF-008', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-008', 'Novo', null, '265 x 76 x 200 cm', '2400 litros • 0 a +8 °C • 220 V', 'Expositor Vertical Linha Suprema Frilux, modelo RF-008. Refrigeração e exposição de bebidas, frios e produtos refrigerados. Porta de vidro duplo, prateleiras reguláveis, iluminação LED, ar forçado, fechamento automático e pés reguláveis. Controlador digital de série. Opcional: vidro lateral duplo. Disponível somente em 220 V.

Capacidade: 2400 litros
Frente: 2650 mm
Lateral: 760 mm
Altura: 2000 mm
Temperatura: 0 a +8 °C
Consumo: 574 kWh/mês
Peso: 215 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf008.webp', true, '2026-12-02T14:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-014-PC', 'Cervejeira Vertical 300 litros RF-014 PC', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-014 PC', 'Novo', null, '50 x 66,3 x 188 cm', '300 litros • +2 / 0 / -6 °C • 127 V ou 220 V', 'Cervejeira Vertical Frilux, modelo RF-014 PC. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 300 litros
Frente: 500 mm
Lateral: 663 mm
Altura: 1880 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 180 kWh/mês
Peso: 60 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf015.webp', true, '2026-12-02T14:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-015', 'Cervejeira Vertical 300 litros RF-015', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-015', 'Novo', null, '50 x 66,3 x 188 cm', '300 litros • +2 / 0 / -6 °C • 127 V ou 220 V', 'Cervejeira Vertical Frilux, modelo RF-015. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 300 litros
Frente: 500 mm
Lateral: 663 mm
Altura: 1880 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 180 kWh/mês
Peso: 60 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf015.webp', true, '2026-12-02T14:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-016', 'Cervejeira Vertical 570 litros RF-016', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-016', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • +2 / 0 / -6 °C • 127 V ou 220 V', 'Cervejeira Vertical Frilux, modelo RF-016. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 297 kWh/mês
Peso: 90 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf016.webp', true, '2026-12-02T14:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-018', 'Cervejeira Vertical 1200 litros RF-018', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-018', 'Novo', null, '132 x 76 x 202,7 cm', '1200 litros • +2 / 0 / -6 °C • 220 V', 'Cervejeira Vertical Frilux, modelo RF-018. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Disponível somente em 220 V.

Capacidade: 1200 litros
Frente: 1320 mm
Lateral: 760 mm
Altura: 2027 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 390 kWh/mês
Peso: 185 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf018.webp', true, '2026-12-02T14:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-012', 'Cervejeira Plus 410 litros RF-012', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-012', 'Novo', null, '66 x 66 x 185 cm', '410 litros • +5 a -6 °C • 127 V ou 220 V', 'Cervejeira Plus Frilux, modelo RF-012. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Porta cega ou de vidro. Disponível em 127 V ou 220 V.

Capacidade: 410 litros
Frente: 660 mm
Lateral: 660 mm
Altura: 1850 mm
Temperatura: +5 a -6 °C
Consumo: 195 kWh/mês
Peso: 85 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf012.webp', true, '2026-12-02T14:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-013', 'Cervejeira Plus 410 litros RF-013', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-013', 'Novo', null, '66 x 66 x 185 cm', '410 litros • +5 a -6 °C • 127 V ou 220 V', 'Cervejeira Plus Frilux, modelo RF-013. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Porta cega ou de vidro. Disponível em 127 V ou 220 V.

Capacidade: 410 litros
Frente: 660 mm
Lateral: 660 mm
Altura: 1850 mm
Temperatura: +5 a -6 °C
Consumo: 195 kWh/mês
Peso: 100 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf013.webp', true, '2026-12-02T14:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-017', 'Cervejeira Porta Curva 570 litros RF-017', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-017', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • +2 / 0 / -6 °C • 127 V ou 220 V', 'Cervejeira Porta Curva Frilux, modelo RF-017. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Cor padrão preta; adesivo opcional. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 265 kWh/mês
Peso: 80 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf017.webp', true, '2026-12-02T14:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-019', 'Cervejeira Porta Curva 1200 litros RF-019', 'Refrigeração', 'Cervejeiras', 'Frilux', 'RF-019', 'Novo', null, '132 x 76 x 200 cm', '1200 litros • +2 / 0 / -6 °C • 220 V', 'Cervejeira Porta Curva Frilux, modelo RF-019. Refrigeração de cervejas e bebidas. Controlador digital, aquecimento no quadro das portas, 3 prateleiras reguláveis e pés reguláveis. Capacidade para 392 garrafas. Cor padrão preta; adesivo opcional. Disponível somente em 220 V.

Capacidade: 1200 litros
Frente: 1320 mm
Lateral: 760 mm
Altura: 2000 mm
Temperatura: +2 / 0 / -6 °C
Consumo: 340 kWh/mês
Peso: 165 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf019.webp', true, '2026-12-02T14:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-003-F', 'Conservador Vertical Porta de Vidro 300 litros RF-003 F', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-003 F', 'Novo', null, '50 x 66,3 x 188 cm', '300 litros • -16 a -23 °C • 220 V', 'Conservador Vertical Porta de Vidro Frilux, modelo RF-003 F. Exposição e conservação de sorvetes e congelados. Porta de vidro para baixa temperatura, LED, ar forçado, prateleiras reguláveis e pés reguláveis. Disponível somente em 220 V.

Capacidade: 300 litros
Frente: 500 mm
Lateral: 663 mm
Altura: 1880 mm
Temperatura: -16 a -23 °C
Consumo: 468 kWh/mês
Peso: 80 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf003f.webp', true, '2026-12-02T14:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-005-F', 'Conservador Vertical Porta de Vidro 570 litros RF-005 F', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-005 F', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • -16 a -23 °C • 220 V', 'Conservador Vertical Porta de Vidro Frilux, modelo RF-005 F. Exposição e conservação de sorvetes e congelados. Porta de vidro para baixa temperatura, LED, ar forçado, prateleiras reguláveis e pés reguláveis. Disponível somente em 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: -16 a -23 °C
Consumo: 662 kWh/mês
Peso: 90 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf005f.webp', true, '2026-12-02T14:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-011-PV', 'Conservador Vertical Porta de Vidro 570 litros RF-011 PV', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-011 PV', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • +5 a -15 °C • 127 V ou 220 V', 'Conservador Vertical Porta de Vidro Frilux, modelo RF-011 PV. Conservação de gelo, congelados e refrigerados. Dupla ação, tubulação em cobre, refrigeração estática e LED. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: +5 a -15 °C
Consumo: 250 kWh/mês
Peso: 102 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf011pv.webp', true, '2026-12-02T14:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-003-ES', 'Conservador Vertical 300 litros RF-003 ES', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-003 ES', 'Novo', null, '50 x 66,3 x 188 cm', '300 litros • +7 a -22 °C • 127 V ou 220 V', 'Conservador Vertical Frilux, modelo RF-003 ES. Conservação de gelo, congelados e refrigerados. Tripla ação, tubulação em cobre, refrigeração estática e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 300 litros
Frente: 500 mm
Lateral: 663 mm
Altura: 1880 mm
Temperatura: +7 a -22 °C
Consumo: 180 kWh/mês
Peso: 60 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf009.webp', true, '2026-12-02T14:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-009', 'Conservador Vertical 420 litros RF-009', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-009', 'Novo', null, '66 x 66 x 185 cm', '420 litros • +7 a -22 °C • 127 V ou 220 V', 'Conservador Vertical Frilux, modelo RF-009. Conservação de gelo, congelados e refrigerados. Tripla ação, tubulação em cobre, refrigeração estática e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 420 litros
Frente: 660 mm
Lateral: 660 mm
Altura: 1850 mm
Temperatura: +7 a -22 °C
Consumo: 127 kWh/mês
Peso: 70 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf009.webp', true, '2026-12-02T14:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-011', 'Conservador Vertical 570 litros RF-011', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-011', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • +7 a -22 °C • 127 V ou 220 V', 'Conservador Vertical Frilux, modelo RF-011. Conservação de gelo, congelados e refrigerados. Tripla ação, tubulação em cobre, refrigeração estática e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: +7 a -22 °C
Consumo: 206 kWh/mês
Peso: 102 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf011.webp', true, '2026-12-02T14:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-101', 'Conservador Horizontal Tampa Cega 204 litros RF-101', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-101', 'Novo', null, '80 x 62,9 x 92 cm', '204 litros • +5 a -22 °C • 127 V ou 220 V', 'Conservador Horizontal Tampa Cega Frilux, modelo RF-101. Conservação de congelados, refrigerados e bebidas. Tubulação em cobre, refrigeração estática, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 204 litros
Frente: 800 mm
Lateral: 629 mm
Altura: 920 mm
Temperatura: +5 a -22 °C
Consumo: 125 kWh/mês
Peso: 61 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf103.webp', true, '2026-12-02T14:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-102', 'Conservador Horizontal Tampa Cega 314 litros RF-102', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-102', 'Novo', null, '110 x 62,9 x 92 cm', '314 litros • +5 a -22 °C • 127 V ou 220 V', 'Conservador Horizontal Tampa Cega Frilux, modelo RF-102. Conservação de congelados, refrigerados e bebidas. Tubulação em cobre, refrigeração estática, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 314 litros
Frente: 1100 mm
Lateral: 629 mm
Altura: 920 mm
Temperatura: +5 a -22 °C
Consumo: 133 kWh/mês
Peso: 69 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf103.webp', true, '2026-12-02T14:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-103', 'Conservador Horizontal Tampa Cega 410 litros RF-103', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-103', 'Novo', null, '132,9 x 62,9 x 92 cm', '410 litros • +5 a -22 °C • 127 V ou 220 V', 'Conservador Horizontal Tampa Cega Frilux, modelo RF-103. Conservação de congelados, refrigerados e bebidas. Tubulação em cobre, refrigeração estática, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 410 litros
Frente: 1329 mm
Lateral: 629 mm
Altura: 920 mm
Temperatura: +5 a -22 °C
Consumo: 135 kWh/mês
Peso: 72 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf103.webp', true, '2026-12-02T14:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-104', 'Conservador Horizontal Tampa Cega 510 litros RF-104', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-104', 'Novo', null, '163,6 x 62,9 x 92 cm', '510 litros • +5 a -22 °C • 127 V ou 220 V', 'Conservador Horizontal Tampa Cega Frilux, modelo RF-104. Conservação de congelados, refrigerados e bebidas. Tubulação em cobre, refrigeração estática, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 510 litros
Frente: 1636 mm
Lateral: 629 mm
Altura: 920 mm
Temperatura: +5 a -22 °C
Consumo: 190 kWh/mês
Peso: 80 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf103.webp', true, '2026-12-02T14:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-105', 'Conservador Horizontal Vidro Plano 204 litros RF-105', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-105', 'Novo', null, '80 x 62,3 x 82,5 cm', '204 litros • +5 a -20 °C • 127 V ou 220 V', 'Conservador Horizontal Vidro Plano Frilux, modelo RF-105. Conservação de congelados, refrigerados e bebidas. Tampas de vidro baixo emissivo, tubulação em cobre, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 204 litros
Frente: 800 mm
Lateral: 623 mm
Altura: 825 mm
Temperatura: +5 a -20 °C
Consumo: 129 kWh/mês
Peso: 56 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf108.webp', true, '2026-12-02T14:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-106', 'Conservador Horizontal Vidro Plano 314 litros RF-106', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-106', 'Novo', null, '110 x 62,3 x 82,5 cm', '314 litros • +5 a -20 °C • 127 V ou 220 V', 'Conservador Horizontal Vidro Plano Frilux, modelo RF-106. Conservação de congelados, refrigerados e bebidas. Tampas de vidro baixo emissivo, tubulação em cobre, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 314 litros
Frente: 1100 mm
Lateral: 623 mm
Altura: 825 mm
Temperatura: +5 a -20 °C
Consumo: 129 kWh/mês
Peso: 65 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf106.webp', true, '2026-12-02T14:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-107', 'Conservador Horizontal Vidro Plano 410 litros RF-107', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-107', 'Novo', null, '132,5 x 62,3 x 82,5 cm', '410 litros • +5 a -20 °C • 127 V ou 220 V', 'Conservador Horizontal Vidro Plano Frilux, modelo RF-107. Conservação de congelados, refrigerados e bebidas. Tampas de vidro baixo emissivo, tubulação em cobre, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 410 litros
Frente: 1325 mm
Lateral: 623 mm
Altura: 825 mm
Temperatura: +5 a -20 °C
Consumo: 151 kWh/mês
Peso: 72 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf108.webp', true, '2026-12-02T14:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-108', 'Conservador Horizontal Vidro Plano 510 litros RF-108', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-108', 'Novo', null, '163,4 x 62,3 x 82,5 cm', '510 litros • +5 a -20 °C • 127 V ou 220 V', 'Conservador Horizontal Vidro Plano Frilux, modelo RF-108. Conservação de congelados, refrigerados e bebidas. Tampas de vidro baixo emissivo, tubulação em cobre, dupla ação e rodízios duplos. Disponível em 127 V ou 220 V.

Capacidade: 510 litros
Frente: 1634 mm
Lateral: 623 mm
Altura: 825 mm
Temperatura: +5 a -20 °C
Consumo: 158 kWh/mês
Peso: 76 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf108.webp', true, '2026-12-02T14:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-311', 'Ilha de Congelados Linha Suprema 600 litros RF-311', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-311', 'Novo', null, '185 x 85 x 85 cm', '600 litros • +8 a -22 °C • Cor preta', 'Ilha de Congelados Linha Suprema Frilux, modelo RF-311. Exposição de congelados e resfriados. Degelo automático, controlador digital, interior em alumínio, grades divisórias, LED e vidros curvos. Opcional: compressor inverter. Cor preta.

Capacidade: 600 litros
Frente: 1850 mm
Lateral: 850 mm
Altura: 850 mm
Temperatura: +8 a -22 °C
Consumo: 324 kWh/mês
Peso: 132 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf311.webp', true, '2026-12-02T14:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-312', 'Ilha de Congelados Linha Suprema 800 litros RF-312', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-312', 'Novo', null, '210 x 85 x 93,5 cm', '800 litros • +8 a -22 °C • Cor preta', 'Ilha de Congelados Linha Suprema Frilux, modelo RF-312. Exposição de congelados e resfriados. Degelo automático, controlador digital, interior em alumínio, grades divisórias, LED e vidros curvos. Opcional: compressor inverter. Cor preta.

Capacidade: 800 litros
Frente: 2100 mm
Lateral: 850 mm
Altura: 935 mm
Temperatura: +8 a -22 °C
Consumo: 331 kWh/mês
Peso: 146 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf312.webp', true, '2026-12-02T14:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-031', 'Ilha de Baixa Temperatura 490 litros RF-031', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-031', 'Novo', null, '200 x 80 x 95 cm', '490 litros • 0 a -18 °C • 127 V ou 220 V', 'Ilha de Baixa Temperatura Frilux, modelo RF-031. Exposição e conservação de congelados. Tubulação em cobre, chapa de aço pré-pintada, grades divisórias, vidros retos baixo emissivo e controlador digital. Disponível em 127 V ou 220 V.

Capacidade: 490 litros
Frente: 2000 mm
Lateral: 800 mm
Altura: 950 mm
Temperatura: 0 a -18 °C
Consumo: 235 kWh/mês
Peso: 130 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf031.webp', true, '2026-12-02T14:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-033', 'Ilha de Baixa Temperatura 750 litros RF-033', 'Refrigeração', 'Conservadores e Ilhas', 'Frilux', 'RF-033', 'Novo', null, '285 x 80 x 95 cm', '750 litros • 0 a -18 °C • 127 V ou 220 V', 'Ilha de Baixa Temperatura Frilux, modelo RF-033. Exposição e conservação de congelados. Tubulação em cobre, chapa de aço pré-pintada, grades divisórias, vidros retos baixo emissivo e controlador digital. Disponível em 127 V ou 220 V.

Capacidade: 750 litros
Frente: 2850 mm
Lateral: 800 mm
Altura: 950 mm
Temperatura: 0 a -18 °C
Consumo: 424 kWh/mês
Peso: 185 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf031.webp', true, '2026-12-02T14:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-005-C', 'Expositor Vertical para Carnes Embaladas 570 litros RF-005 C', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-005 C', 'Novo', null, '72 x 75,8 x 202,7 cm', '570 litros • -5 a +5 °C • 127 V ou 220 V', 'Expositor Vertical para Carnes Embaladas Frilux, modelo RF-005 C. Refrigeração e exposição de carnes embaladas. Porta dupla baixa emissividade, prateleiras reguláveis, LED, ar forçado e controlador digital. Opcional: vidro lateral duplo. Disponível em 127 V ou 220 V.

Capacidade: 570 litros
Frente: 720 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: -5 a +5 °C
Consumo: 199 kWh/mês
Peso: 105 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf005c.webp', true, '2026-12-02T14:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-006-C', 'Expositor Vertical para Carnes Embaladas 1200 litros RF-006 C', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-006 C', 'Novo', null, '132 x 75,8 x 202,7 cm', '1200 litros • -5 a +5 °C • 127 V ou 220 V', 'Expositor Vertical para Carnes Embaladas Frilux, modelo RF-006 C. Refrigeração e exposição de carnes embaladas. Porta dupla baixa emissividade, prateleiras reguláveis, LED, ar forçado e controlador digital. Opcional: vidro lateral duplo. Disponível em 127 V ou 220 V.

Capacidade: 1200 litros
Frente: 1320 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: -5 a +5 °C
Consumo: 350 kWh/mês
Peso: 185 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf006c.webp', true, '2026-12-02T14:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-007-C', 'Expositor Vertical para Carnes Embaladas 1800 litros RF-007 C', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-007 C', 'Novo', null, '200 x 75,8 x 202,7 cm', '1800 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Carnes Embaladas Frilux, modelo RF-007 C. Refrigeração e exposição de carnes embaladas. Porta dupla baixa emissividade, prateleiras reguláveis, LED, ar forçado e controlador digital. Opcional: vidro lateral duplo. Disponível somente em 220 V.

Capacidade: 1800 litros
Frente: 2000 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: -5 a +5 °C
Consumo: 385 kWh/mês
Peso: 199 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf007c.webp', true, '2026-12-02T14:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-008-C', 'Expositor Vertical para Carnes Embaladas 2400 litros RF-008 C', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-008 C', 'Novo', null, '265 x 75,8 x 202,7 cm', '2400 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Carnes Embaladas Frilux, modelo RF-008 C. Refrigeração e exposição de carnes embaladas. Porta dupla baixa emissividade, prateleiras reguláveis, LED, ar forçado e controlador digital. Opcional: vidro lateral duplo. Disponível somente em 220 V.

Capacidade: 2400 litros
Frente: 2650 mm
Lateral: 758 mm
Altura: 2027 mm
Temperatura: -5 a +5 °C
Consumo: 574 kWh/mês
Peso: 215 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf007c.webp', true, '2026-12-02T14:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-020-V', 'Expositor de Frutas e Verduras 700 litros RF-020 V', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-020 V', 'Novo', null, '108 x 57,5 x 200 cm', '700 litros • +2 a +15 °C • 127 V ou 220 V', 'Expositor de Frutas e Verduras Frilux, modelo RF-020 V. Expositor para frutas e verduras. Portas de vidro, 4 prateleiras reguláveis, LED, ar forçado, controlador digital e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 700 litros
Frente: 1080 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: +2 a +15 °C
Consumo: 240 kWh/mês
Peso: 119 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf020v.webp', true, '2026-12-02T14:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-022-V', 'Expositor de Frutas e Verduras 1100 litros RF-022 V', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-022 V', 'Novo', null, '160 x 57,5 x 200 cm', '1100 litros • +2 a +15 °C • 127 V ou 220 V', 'Expositor de Frutas e Verduras Frilux, modelo RF-022 V. Expositor para frutas e verduras. Portas de vidro, 4 prateleiras reguláveis, LED, ar forçado, controlador digital e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1100 litros
Frente: 1600 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: +2 a +15 °C
Consumo: 335 kWh/mês
Peso: 145 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf022v.webp', true, '2026-12-02T14:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-023-V', 'Expositor de Frutas e Verduras 1450 litros RF-023 V', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-023 V', 'Novo', null, '215 x 60 x 200 cm', '1450 litros • +2 a +15 °C • 127 V ou 220 V', 'Expositor de Frutas e Verduras Frilux, modelo RF-023 V. Expositor para frutas e verduras. Portas de vidro, 4 prateleiras reguláveis, LED, ar forçado, controlador digital e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1450 litros
Frente: 2150 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: +2 a +15 °C
Consumo: 355 kWh/mês
Peso: 195 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf024v.webp', true, '2026-12-02T14:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-024-V', 'Expositor de Frutas e Verduras 1720 litros RF-024 V', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-024 V', 'Novo', null, '280 x 60 x 200 cm', '1720 litros • +2 a +15 °C • 127 V ou 220 V', 'Expositor de Frutas e Verduras Frilux, modelo RF-024 V. Expositor para frutas e verduras. Portas de vidro, 4 prateleiras reguláveis, LED, ar forçado, controlador digital e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1720 litros
Frente: 2800 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: +2 a +15 °C
Consumo: 387 kWh/mês
Peso: 265 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf024v.webp', true, '2026-12-02T14:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-020', 'Expositor Vertical 700 litros RF-020', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-020', 'Novo', null, '108 x 57,5 x 200 cm', '700 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Frilux, modelo RF-020. Refrigeração e exposição de frios, laticínios e bebidas. Chapa pré-pintada, vidro duplo temperado com gás argônio, 4 prateleiras, LED, ar forçado e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 700 litros
Frente: 1080 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 240 kWh/mês
Peso: 119 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf020.webp', true, '2026-12-02T14:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-022', 'Expositor Vertical 1100 litros RF-022', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-022', 'Novo', null, '160 x 57,5 x 200 cm', '1100 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Frilux, modelo RF-022. Refrigeração e exposição de frios, laticínios e bebidas. Chapa pré-pintada, vidro duplo temperado com gás argônio, 4 prateleiras, LED, ar forçado e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1100 litros
Frente: 1600 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 335 kWh/mês
Peso: 145 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf022.webp', true, '2026-12-02T14:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-023', 'Expositor Vertical 1450 litros RF-023', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-023', 'Novo', null, '215 x 60 x 200 cm', '1450 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Frilux, modelo RF-023. Refrigeração e exposição de frios, laticínios e bebidas. Chapa pré-pintada, vidro duplo temperado com gás argônio, 4 prateleiras, LED, ar forçado e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1450 litros
Frente: 2150 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 355 kWh/mês
Peso: 195 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf024.webp', true, '2026-12-02T14:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-024', 'Expositor Vertical 1720 litros RF-024', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-024', 'Novo', null, '280 x 60 x 200 cm', '1720 litros • +2 a +8 °C • 127 V ou 220 V', 'Expositor Vertical Frilux, modelo RF-024. Refrigeração e exposição de frios, laticínios e bebidas. Chapa pré-pintada, vidro duplo temperado com gás argônio, 4 prateleiras, LED, ar forçado e degelo automático. Disponível em 127 V ou 220 V.

Capacidade: 1720 litros
Frente: 2800 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 387 kWh/mês
Peso: 265 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf024.webp', true, '2026-12-02T14:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-020-B', 'Expositor Vertical para Bebidas 700 litros RF-020 B', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-020 B', 'Novo', null, '108 x 57,5 x 200 cm', '700 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Bebidas Frilux, modelo RF-020 B. Refrigeração de bebidas. Chapa preta, porta de vidro com aquecimento, 4 prateleiras, LED, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 700 litros
Frente: 1080 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: -5 a +5 °C
Consumo: 310 kWh/mês
Peso: 119 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf020b.webp', true, '2026-12-02T14:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-022-B', 'Expositor Vertical para Bebidas 1100 litros RF-022 B', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-022 B', 'Novo', null, '160 x 57,5 x 200 cm', '1100 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Bebidas Frilux, modelo RF-022 B. Refrigeração de bebidas. Chapa preta, porta de vidro com aquecimento, 4 prateleiras, LED, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 1100 litros
Frente: 1600 mm
Lateral: 575 mm
Altura: 2000 mm
Temperatura: -5 a +5 °C
Consumo: 390 kWh/mês
Peso: 145 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf022b.webp', true, '2026-12-02T14:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-023-B', 'Expositor Vertical para Bebidas 1450 litros RF-023 B', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-023 B', 'Novo', null, '215 x 60 x 200 cm', '1450 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Bebidas Frilux, modelo RF-023 B. Refrigeração de bebidas. Chapa preta, porta de vidro com aquecimento, 4 prateleiras, LED, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 1450 litros
Frente: 2150 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: -5 a +5 °C
Consumo: 450 kWh/mês
Peso: 220 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf024b.webp', true, '2026-12-02T14:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-024-B', 'Expositor Vertical para Bebidas 1720 litros RF-024 B', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-024 B', 'Novo', null, '280 x 60 x 200 cm', '1720 litros • -5 a +5 °C • 220 V', 'Expositor Vertical para Bebidas Frilux, modelo RF-024 B. Refrigeração de bebidas. Chapa preta, porta de vidro com aquecimento, 4 prateleiras, LED, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 1720 litros
Frente: 2800 mm
Lateral: 600 mm
Altura: 2000 mm
Temperatura: -5 a +5 °C
Consumo: 550 kWh/mês
Peso: 265 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf024b.webp', true, '2026-12-02T14:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-053-PLUS', 'Minicâmara para Bebidas 480 garrafas (20 caixas) RF-053 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-053 Plus', 'Novo', null, '110 x 90 x 225 cm', '480 garrafas (20 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Frilux, modelo RF-053 Plus. Refrigeração e estocagem de bebidas. Frente adesivada, controlador digital, 3 níveis de prateleiras, ar forçado e degelo por resistências. Disponível somente em 220 V.

Capacidade: 480 garrafas (20 caixas)
Frente: 1100 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 322 kWh/mês
Peso: 130 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf053.webp', true, '2026-12-02T14:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-055-PLUS', 'Minicâmara para Bebidas 720 garrafas (30 caixas) RF-055 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-055 Plus', 'Novo', null, '155 x 90 x 225 cm', '720 garrafas (30 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Frilux, modelo RF-055 Plus. Refrigeração e estocagem de bebidas. Frente adesivada, controlador digital, 3 níveis de prateleiras, ar forçado e degelo por resistências. Disponível somente em 220 V.

Capacidade: 720 garrafas (30 caixas)
Frente: 1550 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 430 kWh/mês
Peso: 155 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf057.webp', true, '2026-12-02T14:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-057-PLUS', 'Minicâmara para Bebidas 936 garrafas (39 caixas) RF-057 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-057 Plus', 'Novo', null, '200 x 90 x 225 cm', '936 garrafas (39 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Frilux, modelo RF-057 Plus. Refrigeração e estocagem de bebidas. Frente adesivada, controlador digital, 3 níveis de prateleiras, ar forçado e degelo por resistências. Disponível somente em 220 V.

Capacidade: 936 garrafas (39 caixas)
Frente: 2000 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 574 kWh/mês
Peso: 190 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf057.webp', true, '2026-12-02T14:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-059-PLUS', 'Minicâmara para Bebidas 1152 garrafas (48 caixas) RF-059 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-059 Plus', 'Novo', null, '245 x 90 x 225 cm', '1152 garrafas (48 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Frilux, modelo RF-059 Plus. Refrigeração e estocagem de bebidas. Frente adesivada, controlador digital, 3 níveis de prateleiras, ar forçado e degelo por resistências. Disponível somente em 220 V.

Capacidade: 1152 garrafas (48 caixas)
Frente: 2450 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 690 kWh/mês
Peso: 225 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf059.webp', true, '2026-12-02T14:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-053-PLUS-PV', 'Minicâmara para Bebidas Porta de Vidro 480 garrafas (20 caixas) RF-053 Plus PV', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-053 Plus PV', 'Novo', null, '110 x 90 x 225 cm', '480 garrafas (20 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Porta de Vidro Frilux, modelo RF-053 Plus PV. Refrigeração e estocagem de bebidas. Portas de vidro com aquecimento, LED, 3 níveis de prateleiras, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 480 garrafas (20 caixas)
Frente: 1100 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 322 kWh/mês
Peso: 130 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf055pv.webp', true, '2026-12-02T14:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-055-PLUS-PV', 'Minicâmara para Bebidas Porta de Vidro 720 garrafas (30 caixas) RF-055 Plus PV', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-055 Plus PV', 'Novo', null, '155 x 90 x 225 cm', '720 garrafas (30 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Porta de Vidro Frilux, modelo RF-055 Plus PV. Refrigeração e estocagem de bebidas. Portas de vidro com aquecimento, LED, 3 níveis de prateleiras, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 720 garrafas (30 caixas)
Frente: 1550 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 430 kWh/mês
Peso: 155 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf055pv.webp', true, '2026-12-02T14:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-057-PLUS-PV', 'Minicâmara para Bebidas Porta de Vidro 936 garrafas (39 caixas) RF-057 Plus PV', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-057 Plus PV', 'Novo', null, '200 x 90 x 225 cm', '936 garrafas (39 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Porta de Vidro Frilux, modelo RF-057 Plus PV. Refrigeração e estocagem de bebidas. Portas de vidro com aquecimento, LED, 3 níveis de prateleiras, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 936 garrafas (39 caixas)
Frente: 2000 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 574 kWh/mês
Peso: 190 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf055pv.webp', true, '2026-12-02T14:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-059-PLUS-PV', 'Minicâmara para Bebidas Porta de Vidro 1152 garrafas (48 caixas) RF-059 Plus PV', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-059 Plus PV', 'Novo', null, '245 x 90 x 225 cm', '1152 garrafas (48 caixas) • -5 a +5 °C • 220 V', 'Minicâmara para Bebidas Porta de Vidro Frilux, modelo RF-059 Plus PV. Refrigeração e estocagem de bebidas. Portas de vidro com aquecimento, LED, 3 níveis de prateleiras, ar forçado e controlador digital. Disponível somente em 220 V.

Capacidade: 1152 garrafas (48 caixas)
Frente: 2450 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: -5 a +5 °C
Consumo: 690 kWh/mês
Peso: 225 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf055pv.webp', true, '2026-12-02T15:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-034-C', 'Balcão para Chopp 2 barris de 50 L RF-034 C', 'Refrigeração', 'Balcões', 'Frilux', 'RF-034 C', 'Novo', null, '150 x 66 x 100 cm', '2 barris de 50 L • -2 a +5 °C • 127 V ou 220 V', 'Balcão para Chopp Frilux, modelo RF-034 C. Refrigeração de chopp e bebidas. Revestimento externo inox, ar forçado, controlador digital e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 2 barris de 50 L
Frente: 1500 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: -2 a +5 °C
Consumo: 176 kWh/mês
Peso: 101 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf038c.webp', true, '2026-12-02T15:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-038-C', 'Balcão para Chopp 3 barris de 50 L RF-038 C', 'Refrigeração', 'Balcões', 'Frilux', 'RF-038 C', 'Novo', null, '190 x 66 x 100 cm', '3 barris de 50 L • -2 a +5 °C • 127 V ou 220 V', 'Balcão para Chopp Frilux, modelo RF-038 C. Refrigeração de chopp e bebidas. Revestimento externo inox, ar forçado, controlador digital e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 3 barris de 50 L
Frente: 1900 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: -2 a +5 °C
Consumo: 185 kWh/mês
Peso: 128 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf038c.webp', true, '2026-12-02T15:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-042-C', 'Balcão para Chopp 4 barris de 50 L RF-042 C', 'Refrigeração', 'Balcões', 'Frilux', 'RF-042 C', 'Novo', null, '250 x 66 x 100 cm', '4 barris de 50 L • -2 a +5 °C • 127 V ou 220 V', 'Balcão para Chopp Frilux, modelo RF-042 C. Refrigeração de chopp e bebidas. Revestimento externo inox, ar forçado, controlador digital e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 4 barris de 50 L
Frente: 2500 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: -2 a +5 °C
Consumo: 290 kWh/mês
Peso: 170 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf038c.webp', true, '2026-12-02T15:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-046-C', 'Balcão para Chopp 5 barris de 50 L RF-046 C', 'Refrigeração', 'Balcões', 'Frilux', 'RF-046 C', 'Novo', null, '290 x 66 x 100 cm', '5 barris de 50 L • -2 a +5 °C • 127 V ou 220 V', 'Balcão para Chopp Frilux, modelo RF-046 C. Refrigeração de chopp e bebidas. Revestimento externo inox, ar forçado, controlador digital e pés reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 5 barris de 50 L
Frente: 2900 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: -2 a +5 °C
Consumo: 304 kWh/mês
Peso: 196 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf038c.webp', true, '2026-12-02T15:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-034', 'Balcão de Serviço Refrigerado 355 litros RF-034', 'Refrigeração', 'Balcões', 'Frilux', 'RF-034', 'Novo', null, '150 x 66 x 100 cm', '355 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Refrigerado Frilux, modelo RF-034. Conservação de bebidas, frios e alimentos. Externo em inox, interno galvanizado, ar forçado e controlador digital. Opcionais: cuba, interno ou total em inox 304. Disponível em 127 V ou 220 V.

Capacidade: 355 litros
Frente: 1500 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: +2 a +7 °C
Consumo: 176 kWh/mês
Peso: 82 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf034.webp', true, '2026-12-02T15:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-038', 'Balcão de Serviço Refrigerado 500 litros RF-038', 'Refrigeração', 'Balcões', 'Frilux', 'RF-038', 'Novo', null, '190 x 66 x 100 cm', '500 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Refrigerado Frilux, modelo RF-038. Conservação de bebidas, frios e alimentos. Externo em inox, interno galvanizado, ar forçado e controlador digital. Opcionais: cuba, interno ou total em inox 304. Disponível em 127 V ou 220 V.

Capacidade: 500 litros
Frente: 1900 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: +2 a +7 °C
Consumo: 185 kWh/mês
Peso: 105 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf038.webp', true, '2026-12-02T15:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-042', 'Balcão de Serviço Refrigerado 750 litros RF-042', 'Refrigeração', 'Balcões', 'Frilux', 'RF-042', 'Novo', null, '250 x 66 x 100 cm', '750 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Refrigerado Frilux, modelo RF-042. Conservação de bebidas, frios e alimentos. Externo em inox, interno galvanizado, ar forçado e controlador digital. Opcionais: cuba, interno ou total em inox 304. Disponível em 127 V ou 220 V.

Capacidade: 750 litros
Frente: 2500 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: +2 a +7 °C
Consumo: 290 kWh/mês
Peso: 138 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf042.webp', true, '2026-12-02T15:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-046', 'Balcão de Serviço Refrigerado 860 litros RF-046', 'Refrigeração', 'Balcões', 'Frilux', 'RF-046', 'Novo', null, '290 x 66 x 100 cm', '860 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Refrigerado Frilux, modelo RF-046. Conservação de bebidas, frios e alimentos. Externo em inox, interno galvanizado, ar forçado e controlador digital. Opcionais: cuba, interno ou total em inox 304. Disponível em 127 V ou 220 V.

Capacidade: 860 litros
Frente: 2900 mm
Lateral: 660 mm
Altura: 1000 mm
Temperatura: +2 a +7 °C
Consumo: 304 kWh/mês
Peso: 175 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf046.webp', true, '2026-12-02T15:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-037', 'Balcão de Serviço Condimentador 355 litros RF-037', 'Refrigeração', 'Balcões', 'Frilux', 'RF-037', 'Novo', null, '150 x 66 x 100 cm', '355 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Condimentador Frilux, modelo RF-037. Refrigeração de condimentos, frios e bebidas. Externo em inox, tanque com refrigeração estática e depósito com ar forçado. Cubas opcionais (1/6 x 100). Disponível em 127 V ou 220 V.

Capacidade: 355 litros
Frente: 1500 mm
Lateral: 660 mm
Altura: 1000/1350 mm
Temperatura: +2 a +7 °C
Consumo: 176 kWh/mês
Peso: 101 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf037.webp', true, '2026-12-02T15:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-041', 'Balcão de Serviço Condimentador 500 litros RF-041', 'Refrigeração', 'Balcões', 'Frilux', 'RF-041', 'Novo', null, '190 x 66 x 100 cm', '500 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Condimentador Frilux, modelo RF-041. Refrigeração de condimentos, frios e bebidas. Externo em inox, tanque com refrigeração estática e depósito com ar forçado. Cubas opcionais (1/6 x 100). Disponível em 127 V ou 220 V.

Capacidade: 500 litros
Frente: 1900 mm
Lateral: 660 mm
Altura: 1000/1350 mm
Temperatura: +2 a +7 °C
Consumo: 185 kWh/mês
Peso: 128 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf041.webp', true, '2026-12-02T15:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-045', 'Balcão de Serviço Condimentador 720 litros RF-045', 'Refrigeração', 'Balcões', 'Frilux', 'RF-045', 'Novo', null, '250 x 66 x 100 cm', '720 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Condimentador Frilux, modelo RF-045. Refrigeração de condimentos, frios e bebidas. Externo em inox, tanque com refrigeração estática e depósito com ar forçado. Cubas opcionais (1/6 x 100). Disponível em 127 V ou 220 V.

Capacidade: 720 litros
Frente: 2500 mm
Lateral: 660 mm
Altura: 1000/1350 mm
Temperatura: +2 a +7 °C
Consumo: 290 kWh/mês
Peso: 170 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf041.webp', true, '2026-12-02T15:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-049', 'Balcão de Serviço Condimentador 860 litros RF-049', 'Refrigeração', 'Balcões', 'Frilux', 'RF-049', 'Novo', null, '290 x 66 x 100 cm', '860 litros • +2 a +7 °C • 127 V ou 220 V', 'Balcão de Serviço Condimentador Frilux, modelo RF-049. Refrigeração de condimentos, frios e bebidas. Externo em inox, tanque com refrigeração estática e depósito com ar forçado. Cubas opcionais (1/6 x 100). Disponível em 127 V ou 220 V.

Capacidade: 860 litros
Frente: 2900 mm
Lateral: 660 mm
Altura: 1000/1350 mm
Temperatura: +2 a +7 °C
Consumo: 304 kWh/mês
Peso: 196 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf041.webp', true, '2026-12-02T15:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-051', 'Pass-Through Refrigerado 24 GNs 1/1 RF-051', 'Refrigeração', 'Geladeiras e Pass-Through', 'Frilux', 'RF-051', 'Novo', null, '71 x 80 x 205 cm', '24 GNs 1/1 • +2 a +10 °C • 220 V', 'Pass-Through Refrigerado Frilux, modelo RF-051. Conservação de alimentos prontos. Aço inox 430, controlador digital e rodízios com travas. Cubas GN não acompanham. Disponível somente em 220 V.

Capacidade: 24 GNs 1/1
Frente: 710 mm
Lateral: 800 mm
Altura: 2050 mm
Temperatura: +2 a +10 °C
Consumo: 260 kWh/mês
Peso: 102 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf051.webp', true, '2026-12-02T15:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-003', 'Pass-Through Aquecido 24 GNs 1/1 EF-003', 'Cocção', 'Estufas e Pass-Through', 'Frilux', 'EF-003', 'Novo', null, '71 x 80 x 205 cm', '24 GNs 1/1 • +30 a +75 °C • 220 V', 'Pass-Through Aquecido Frilux, modelo EF-003. Conservação de alimentos prontos. Aço inox 430, controlador digital e rodízios com travas. Cubas GN não acompanham. Disponível somente em 220 V.

Capacidade: 24 GNs 1/1
Frente: 710 mm
Lateral: 800 mm
Altura: 2050 mm
Temperatura: +30 a +75 °C
Consumo: 504 kWh/mês
Peso: 86 kg', 'Garantia de fábrica', 0, '/assets/frilux/ef003.webp', true, '2026-12-02T15:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-062', 'Minicâmara Comercial Luxo 400 litros RF-062', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-062', 'Novo', null, '66 x 66 x 190 cm', '400 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Luxo Frilux, modelo RF-062. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 400 litros
Frente: 660 mm
Lateral: 660 mm
Altura: 1900 mm
Temperatura: +2 a +8 °C
Consumo: 267 kWh/mês
Peso: 70 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf064.webp', true, '2026-12-02T15:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-064', 'Minicâmara Comercial Luxo 900 litros RF-064', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-064', 'Novo', null, '122 x 70 x 200 cm', '900 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Luxo Frilux, modelo RF-064. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 900 litros
Frente: 1220 mm
Lateral: 700 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 255 kWh/mês
Peso: 130 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf064.webp', true, '2026-12-02T15:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-067', 'Minicâmara Comercial Luxo 1400 litros RF-067', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-067', 'Novo', null, '180 x 70 x 200 cm', '1400 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Luxo Frilux, modelo RF-067. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 1400 litros
Frente: 1800 mm
Lateral: 700 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 281 kWh/mês
Peso: 170 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf067.webp', true, '2026-12-02T15:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-065', 'Minicâmara Comercial Porta de Vidro 900 litros RF-065', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-065', 'Novo', null, '122 x 70 x 200 cm', '900 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Porta de Vidro Frilux, modelo RF-065. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 900 litros
Frente: 1220 mm
Lateral: 700 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 257 kWh/mês
Peso: 130 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf065.webp', true, '2026-12-02T15:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-068', 'Minicâmara Comercial Porta de Vidro 1400 litros RF-068', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-068', 'Novo', null, '180 x 70 x 200 cm', '1400 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Porta de Vidro Frilux, modelo RF-068. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 1400 litros
Frente: 1800 mm
Lateral: 700 mm
Altura: 2000 mm
Temperatura: +2 a +8 °C
Consumo: 350 kWh/mês
Peso: 170 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf068.webp', true, '2026-12-02T15:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-064-PLUS', 'Minicâmara Comercial Plus Preta 700 litros RF-064 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-064 Plus', 'Novo', null, '108 x 57,5 x 197 cm', '700 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Plus Preta Frilux, modelo RF-064 Plus. Conservação e estocagem de alimentos. Externo preto, interno galvanizado, ar forçado e controlador digital. Disponível em 127 V ou 220 V.

Capacidade: 700 litros
Frente: 1080 mm
Lateral: 575 mm
Altura: 1970 mm
Temperatura: +2 a +8 °C
Consumo: 225 kWh/mês
Peso: 99 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf064p.webp', true, '2026-12-02T15:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-067-PLUS', 'Minicâmara Comercial Plus Preta 1100 litros RF-067 Plus', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-067 Plus', 'Novo', null, '160 x 57,5 x 197 cm', '1100 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Plus Preta Frilux, modelo RF-067 Plus. Conservação e estocagem de alimentos. Externo preto, interno galvanizado, ar forçado e controlador digital. Disponível em 127 V ou 220 V.

Capacidade: 1100 litros
Frente: 1600 mm
Lateral: 575 mm
Altura: 1970 mm
Temperatura: +2 a +8 °C
Consumo: 261 kWh/mês
Peso: 144 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf064p.webp', true, '2026-12-02T15:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-064-E', 'Minicâmara Comercial Economic 700 litros RF-064 E', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-064 E', 'Novo', null, '108 x 57,5 x 197 cm', '700 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Economic Frilux, modelo RF-064 E. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 700 litros
Frente: 1080 mm
Lateral: 575 mm
Altura: 1970 mm
Temperatura: +2 a +8 °C
Consumo: 225 kWh/mês
Peso: 99 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf064e.webp', true, '2026-12-02T15:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-067-E', 'Minicâmara Comercial Economic 1100 litros RF-067 E', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-067 E', 'Novo', null, '160 x 57,5 x 197 cm', '1100 litros • +2 a +8 °C • 127 V ou 220 V', 'Minicâmara Comercial Economic Frilux, modelo RF-067 E. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível em 127 V ou 220 V.

Capacidade: 1100 litros
Frente: 1600 mm
Lateral: 575 mm
Altura: 1970 mm
Temperatura: +2 a +8 °C
Consumo: 261 kWh/mês
Peso: 144 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf064e.webp', true, '2026-12-02T15:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-062-T', 'Minicâmara Comercial para Congelados 550 litros RF-062 T', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-062 T', 'Novo', null, '66 x 75 x 200 cm', '550 litros • +5 a -15 °C • 220 V', 'Minicâmara Comercial para Congelados Frilux, modelo RF-062 T. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível somente em 220 V.

Capacidade: 550 litros
Frente: 660 mm
Lateral: 750 mm
Altura: 2000 mm
Temperatura: +5 a -15 °C
Consumo: 330 kWh/mês
Peso: 102 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf062t.webp', true, '2026-12-02T15:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-066', 'Minicâmara Comercial para Congelados 900 litros RF-066', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-066', 'Novo', null, '122 x 70 x 200 cm', '900 litros • +5 a -15 °C • 220 V', 'Minicâmara Comercial para Congelados Frilux, modelo RF-066. Conservação e estocagem de alimentos. Externo em inox, interno galvanizado, ar forçado, controlador digital e prateleiras reguláveis. Disponível somente em 220 V.

Capacidade: 900 litros
Frente: 1220 mm
Lateral: 700 mm
Altura: 2000 mm
Temperatura: +5 a -15 °C
Consumo: 476 kWh/mês
Peso: 130 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf066.webp', true, '2026-12-02T15:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-052', 'Minicâmara para Carnes Inox 1300 litros, 1 porta, até 450 kg RF-052', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-052', 'Novo', null, '110 x 90 x 225 cm', '1300 litros, 1 porta, até 450 kg • 0 a +7 °C • 127 V ou 220 V', 'Minicâmara para Carnes Inox Frilux, modelo RF-052. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo em inox. Disponível em 127 V ou 220 V.

Capacidade: 1300 litros, 1 porta, até 450 kg
Frente: 1100 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 307 kWh/mês
Peso: 126 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf052.webp', true, '2026-12-02T15:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-054', 'Minicâmara para Carnes Inox 1800 litros, 2 portas, até 600 kg RF-054', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-054', 'Novo', null, '155 x 90 x 225 cm', '1800 litros, 2 portas, até 600 kg • 0 a +7 °C • 127 V ou 220 V', 'Minicâmara para Carnes Inox Frilux, modelo RF-054. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo em inox. Disponível em 127 V ou 220 V.

Capacidade: 1800 litros, 2 portas, até 600 kg
Frente: 1550 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 322 kWh/mês
Peso: 155 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf054.webp', true, '2026-12-02T15:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-056', 'Minicâmara para Carnes Inox 2400 litros, 2 portas, até 800 kg RF-056', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-056', 'Novo', null, '200 x 90 x 225 cm', '2400 litros, 2 portas, até 800 kg • 0 a +7 °C • 127 V ou 220 V', 'Minicâmara para Carnes Inox Frilux, modelo RF-056. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo em inox. Disponível em 127 V ou 220 V.

Capacidade: 2400 litros, 2 portas, até 800 kg
Frente: 2000 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 330 kWh/mês
Peso: 190 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf056.webp', true, '2026-12-02T15:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-058', 'Minicâmara para Carnes Inox 3000 litros, 3 portas, até 1000 kg RF-058', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-058', 'Novo', null, '245 x 90 x 225 cm', '3000 litros, 3 portas, até 1000 kg • 0 a +7 °C • 127 V ou 220 V', 'Minicâmara para Carnes Inox Frilux, modelo RF-058. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo em inox. Disponível em 127 V ou 220 V.

Capacidade: 3000 litros, 3 portas, até 1000 kg
Frente: 2450 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 574 kWh/mês
Peso: 225 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf058.webp', true, '2026-12-02T15:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-060', 'Minicâmara para Carnes Inox 3750 litros, 4 portas, até 1250 kg RF-060', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-060', 'Novo', null, '303 x 90 x 225 cm', '3750 litros, 4 portas, até 1250 kg • 0 a +7 °C • 127 V ou 220 V', 'Minicâmara para Carnes Inox Frilux, modelo RF-060. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo em inox. Disponível em 127 V ou 220 V.

Capacidade: 3750 litros, 4 portas, até 1250 kg
Frente: 3030 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 600 kWh/mês
Peso: 265 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf054.webp', true, '2026-12-02T15:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-052-PR', 'Minicâmara para Carnes Plus Preta 1300 litros, 1 porta, até 450 kg RF-052 PR', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-052 PR', 'Novo', null, '110 x 90 x 225 cm', '1300 litros, 1 porta, até 450 kg • 0 a +7 °C', 'Minicâmara para Carnes Plus Preta Frilux, modelo RF-052 PR. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo preto, fundo interno em inox. 

Capacidade: 1300 litros, 1 porta, até 450 kg
Frente: 1100 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 307 kWh/mês
Peso: 126 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf056pr.webp', true, '2026-12-02T15:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-054-PR', 'Minicâmara para Carnes Plus Preta 1800 litros, 2 portas, até 600 kg RF-054 PR', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-054 PR', 'Novo', null, '155 x 90 x 225 cm', '1800 litros, 2 portas, até 600 kg • 0 a +7 °C', 'Minicâmara para Carnes Plus Preta Frilux, modelo RF-054 PR. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo preto, fundo interno em inox. 

Capacidade: 1800 litros, 2 portas, até 600 kg
Frente: 1550 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 322 kWh/mês
Peso: 155 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf056pr.webp', true, '2026-12-02T15:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-056-PR', 'Minicâmara para Carnes Plus Preta 2400 litros, 2 portas, até 800 kg RF-056 PR', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-056 PR', 'Novo', null, '200 x 90 x 225 cm', '2400 litros, 2 portas, até 800 kg • 0 a +7 °C', 'Minicâmara para Carnes Plus Preta Frilux, modelo RF-056 PR. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo preto, fundo interno em inox. 

Capacidade: 2400 litros, 2 portas, até 800 kg
Frente: 2000 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 330 kWh/mês
Peso: 190 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf056pr.webp', true, '2026-12-02T15:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-058-PR', 'Minicâmara para Carnes Plus Preta 3000 litros, 3 portas, até 1000 kg RF-058 PR', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-058 PR', 'Novo', null, '245 x 90 x 225 cm', '3000 litros, 3 portas, até 1000 kg • 0 a +7 °C', 'Minicâmara para Carnes Plus Preta Frilux, modelo RF-058 PR. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo preto, fundo interno em inox. 

Capacidade: 3000 litros, 3 portas, até 1000 kg
Frente: 2450 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 574 kWh/mês
Peso: 225 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf056pr.webp', true, '2026-12-02T15:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-060-PR', 'Minicâmara para Carnes Plus Preta 3750 litros, 4 portas, até 1250 kg RF-060 PR', 'Refrigeração', 'Minicâmaras', 'Frilux', 'RF-060 PR', 'Novo', null, '303 x 90 x 225 cm', '3750 litros, 4 portas, até 1250 kg • 0 a +7 °C', 'Minicâmara para Carnes Plus Preta Frilux, modelo RF-060 PR. Estocagem de carnes, aves e frios não congelados. Gancheiras, degelo automático, controlador digital, ar forçado e pés reguláveis. Externo preto, fundo interno em inox. 

Capacidade: 3750 litros, 4 portas, até 1250 kg
Frente: 3030 mm
Lateral: 900 mm
Altura: 2250 mm
Temperatura: 0 a +7 °C
Consumo: 600 kWh/mês
Peso: 265 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf056pr.webp', true, '2026-12-02T15:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-114-B', 'Câmara de Fermentação Climatic 20 esteiras RF-114 B', 'Padaria', 'Fermentação e Armários', 'Frilux', 'RF-114 B', 'Novo', null, '76 x 91,5 x 205 cm', '20 esteiras • Refrigera até +8 °C e aquece até +40 °C • 220 V', 'Câmara de Fermentação Climatic Frilux, modelo RF-114 B. Retardo e aceleração do crescimento de pães. Interno em inox, vaporização automática, ar forçado, suportes para esteiras 58x68 e rodízios reforçados. Disponível somente em 220 V.

Capacidade: 20 esteiras
Frente: 760 mm
Lateral: 915 mm
Altura: 2050 mm
Temperatura: Refrigera até +8 °C e aquece até +40 °C
Consumo: 297 kWh/mês
Peso: 120 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf118.webp', true, '2026-12-02T15:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-118', 'Câmara de Fermentação Climatic 20 esteiras RF-118', 'Padaria', 'Fermentação e Armários', 'Frilux', 'RF-118', 'Novo', null, '76 x 91,5 x 205 cm', '20 esteiras • Refrigera até +8 °C e aquece até +40 °C • 220 V', 'Câmara de Fermentação Climatic Frilux, modelo RF-118. Retardo e aceleração do crescimento de pães. Interno em inox, vaporização automática, ar forçado, suportes para esteiras 58x68 e rodízios reforçados. Disponível somente em 220 V.

Capacidade: 20 esteiras
Frente: 760 mm
Lateral: 915 mm
Altura: 2050 mm
Temperatura: Refrigera até +8 °C e aquece até +40 °C
Consumo: 297 kWh/mês
Peso: 120 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf118.webp', true, '2026-12-02T15:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-116-B', 'Câmara de Fermentação Climatic 40 esteiras RF-116 B', 'Padaria', 'Fermentação e Armários', 'Frilux', 'RF-116 B', 'Novo', null, '72 x 187 x 217 cm', '40 esteiras • Refrigera até +8 °C e aquece até +40 °C • 220 V', 'Câmara de Fermentação Climatic Frilux, modelo RF-116 B. Retardo e aceleração do crescimento de pães. Interno em inox, vaporização automática, ar forçado, suportes para esteiras 58x68 e rodízios reforçados. Disponível somente em 220 V.

Capacidade: 40 esteiras
Frente: 720 mm
Lateral: 1870 mm
Altura: 2170 mm
Temperatura: Refrigera até +8 °C e aquece até +40 °C
Consumo: 415 kWh/mês
Peso: 163 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf118.webp', true, '2026-12-02T15:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-120', 'Câmara de Fermentação Climatic 40 esteiras RF-120', 'Padaria', 'Fermentação e Armários', 'Frilux', 'RF-120', 'Novo', null, '72 x 187 x 217 cm', '40 esteiras • Refrigera até +8 °C e aquece até +40 °C • 220 V', 'Câmara de Fermentação Climatic Frilux, modelo RF-120. Retardo e aceleração do crescimento de pães. Interno em inox, vaporização automática, ar forçado, suportes para esteiras 58x68 e rodízios reforçados. Disponível somente em 220 V.

Capacidade: 40 esteiras
Frente: 720 mm
Lateral: 1870 mm
Altura: 2170 mm
Temperatura: Refrigera até +8 °C e aquece até +40 °C
Consumo: 415 kWh/mês
Peso: 163 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf118.webp', true, '2026-12-02T15:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-301-S', 'Vitrine Refrigerada Suprema 65 cm RF-301 S', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-301 S', 'Novo', null, '65 x 66 x 129 cm', '+3 a +12 °C • 127 V ou 220 V', 'Vitrine Refrigerada Suprema Frilux, modelo RF-301 S. Exposição de produtos refrigerados. Vidros duplos low-e, inox, LED em todos os níveis, ar forçado e prateleiras de vidro. Disponível em 127 V ou 220 V.

Frente: 650 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: +3 a +12 °C
Consumo: 185 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf301.webp', true, '2026-12-02T15:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-302-S', 'Vitrine Refrigerada Suprema 100 cm RF-302 S', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-302 S', 'Novo', null, '100 x 66 x 129 cm', '+3 a +12 °C • 127 V ou 220 V', 'Vitrine Refrigerada Suprema Frilux, modelo RF-302 S. Exposição de produtos refrigerados. Vidros duplos low-e, inox, LED em todos os níveis, ar forçado e prateleiras de vidro. Disponível em 127 V ou 220 V.

Frente: 1000 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: +3 a +12 °C
Consumo: 190 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf302.webp', true, '2026-12-02T15:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-303-S', 'Vitrine Refrigerada Suprema 150 cm RF-303 S', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-303 S', 'Novo', null, '150 x 66 x 129 cm', '+3 a +12 °C • 127 V ou 220 V', 'Vitrine Refrigerada Suprema Frilux, modelo RF-303 S. Exposição de produtos refrigerados. Vidros duplos low-e, inox, LED em todos os níveis, ar forçado e prateleiras de vidro. Disponível em 127 V ou 220 V.

Frente: 1500 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: +3 a +12 °C
Consumo: 260 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf303.webp', true, '2026-12-02T15:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-304-S', 'Vitrine Refrigerada Suprema 200 cm RF-304 S', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-304 S', 'Novo', null, '200 x 66 x 129 cm', '+3 a +12 °C • 127 V ou 220 V', 'Vitrine Refrigerada Suprema Frilux, modelo RF-304 S. Exposição de produtos refrigerados. Vidros duplos low-e, inox, LED em todos os níveis, ar forçado e prateleiras de vidro. Disponível em 127 V ou 220 V.

Frente: 2000 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: +3 a +12 °C
Consumo: 350 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf304.webp', true, '2026-12-02T15:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-201-S', 'Vitrine Aquecida Suprema 65 cm EF-201 S', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-201 S', 'Novo', null, '65 x 66 x 129 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Suprema Frilux, modelo EF-201 S. Exposição de produtos aquecidos ou neutros. Inox, LED em todos os níveis e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 650 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: até 65 °C
Consumo: 307 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/ef201.webp', true, '2026-12-02T15:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-202-S', 'Vitrine Aquecida Suprema 100 cm EF-202 S', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-202 S', 'Novo', null, '100 x 66 x 129 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Suprema Frilux, modelo EF-202 S. Exposição de produtos aquecidos ou neutros. Inox, LED em todos os níveis e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1000 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: até 65 °C
Consumo: 322 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/ef201.webp', true, '2026-12-02T15:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-203-S', 'Vitrine Aquecida Suprema 150 cm EF-203 S', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-203 S', 'Novo', null, '150 x 66 x 129 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Suprema Frilux, modelo EF-203 S. Exposição de produtos aquecidos ou neutros. Inox, LED em todos os níveis e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1500 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: até 65 °C
Consumo: 307 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/ef201.webp', true, '2026-12-02T15:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-204-S', 'Vitrine Aquecida Suprema 200 cm EF-204 S', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-204 S', 'Novo', null, '200 x 66 x 129 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Suprema Frilux, modelo EF-204 S. Exposição de produtos aquecidos ou neutros. Inox, LED em todos os níveis e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 2000 mm
Lateral: 660 mm
Altura: 1290 mm
Temperatura: até 65 °C
Consumo: 322 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/ef201.webp', true, '2026-12-02T15:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-101-S', 'Vitrine Neutra Suprema 65 cm VF-101 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-101 S', 'Novo', null, '65 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-101 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 650 mm
Lateral: 660 mm
Altura: 1290 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-102-S', 'Vitrine Neutra Suprema 100 cm VF-102 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-102 S', 'Novo', null, '100 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-102 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1000 mm
Lateral: 660 mm
Altura: 1290 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-103-S', 'Vitrine Neutra Suprema 150 cm VF-103 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-103 S', 'Novo', null, '150 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-103 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1500 mm
Lateral: 660 mm
Altura: 1290 mm', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-104-S', 'Vitrine Neutra Suprema 200 cm VF-104 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-104 S', 'Novo', null, '200 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-104 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 2000 mm
Lateral: 660 mm
Altura: 1290 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-105-S', 'Vitrine Neutra Suprema 65 cm VF-105 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-105 S', 'Novo', null, '65 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-105 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 650 mm
Lateral: 660 mm
Altura: 1290 mm', 'Garantia de fábrica', 0, '/assets/frilux/vf105.webp', true, '2026-12-02T15:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-106-S', 'Vitrine Neutra Suprema 100 cm VF-106 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-106 S', 'Novo', null, '100 x 66 x 129 cm', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-106 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1000 mm
Lateral: 660 mm
Altura: 1290 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-107-S', 'Vitrine Neutra Suprema 94 cm VF-107 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-107 S', 'Novo', null, '94 cm (frente) x 55 cm (altura)', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-107 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 940 mm
Altura: 550 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf103.webp', true, '2026-12-02T15:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-108-S', 'Vitrine Neutra Suprema 94 cm VF-108 S', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-108 S', 'Novo', null, '94 cm (frente) x 117 cm (altura)', '127 V ou 220 V', 'Vitrine Neutra Suprema Frilux, modelo VF-108 S. Exposição de doces, pães e secos. Inox, LED, prateleiras de vidro e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 940 mm
Altura: 1170 mm', 'Garantia de fábrica', 0, '/assets/frilux/vf108.webp', true, '2026-12-02T15:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-001-S', 'Expositor Giratório Suprema 550 litros RF-001 S', 'Refrigeração', 'Expositores e Visa Coolers', 'Frilux', 'RF-001 S', 'Novo', null, '65 x 66 x 210 cm', '550 litros • +3 a +12 °C • 220 V', 'Expositor Giratório Suprema Frilux, modelo RF-001 S. Refrigeração de tortas, bolos e sobremesas. 4 lados em vidro duplo, 6 prateleiras giratórias, LED e controlador digital. Disponível somente em 220 V.

Capacidade: 550 litros
Frente: 650 mm
Lateral: 660 mm
Altura: 2100 mm
Temperatura: +3 a +12 °C
Consumo: 370 kWh/mês
Peso: 135 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf001s.webp', true, '2026-12-02T15:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-321-V', 'Vitrine Refrigerada Versátil para Bebidas 123 cm RF-321 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-321 V', 'Novo', null, '123 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Bebidas Frilux, modelo RF-321 V. Exposição de bebidas e laticínios. Uma ou duas placas frias, LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1230 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C
Consumo: 161 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf322.webp', true, '2026-12-02T15:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-322-V', 'Vitrine Refrigerada Versátil para Bebidas 123 cm RF-322 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-322 V', 'Novo', null, '123 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Bebidas Frilux, modelo RF-322 V. Exposição de bebidas e laticínios. Uma ou duas placas frias, LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1230 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C
Consumo: 161 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf322.webp', true, '2026-12-02T15:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-325-V', 'Vitrine Refrigerada Versátil para Bebidas 178 cm RF-325 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-325 V', 'Novo', null, '178 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Bebidas Frilux, modelo RF-325 V. Exposição de bebidas e laticínios. Uma ou duas placas frias, LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C
Consumo: 185 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf322.webp', true, '2026-12-02T15:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-326-V', 'Vitrine Refrigerada Versátil para Bebidas 178 cm RF-326 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-326 V', 'Novo', null, '178 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Bebidas Frilux, modelo RF-326 V. Exposição de bebidas e laticínios. Uma ou duas placas frias, LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C
Consumo: 185 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf322.webp', true, '2026-12-02T16:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-351-V', 'Vitrine Refrigerada Versátil para Confeitaria 78 cm RF-351 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-351 V', 'Novo', null, '78 x 57 x 112 cm', '+1 a +10 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Confeitaria Frilux, modelo RF-351 V. Exposição de confeitaria resfriada. Controlador digital, ar forçado, LED e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: +1 a +10 °C
Consumo: 161 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf352.webp', true, '2026-12-02T16:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-352-V', 'Vitrine Refrigerada Versátil para Confeitaria 123 cm RF-352 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-352 V', 'Novo', null, '123 x 57 x 112 cm', '+1 a +10 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Confeitaria Frilux, modelo RF-352 V. Exposição de confeitaria resfriada. Controlador digital, ar forçado, LED e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1230 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: +1 a +10 °C
Consumo: 200 kWh/mês', 'Garantia de fábrica', 0, '/assets/frilux/rf352.webp', true, '2026-12-02T16:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-354-V', 'Vitrine Refrigerada Versátil para Confeitaria 178 cm RF-354 V', 'Refrigeração', 'Vitrines Refrigeradas', 'Frilux', 'RF-354 V', 'Novo', null, '178 x 57 x 112 cm', '+1 a +10 °C • 127 V ou 220 V', 'Vitrine Refrigerada Versátil para Confeitaria Frilux, modelo RF-354 V. Exposição de confeitaria resfriada. Controlador digital, ar forçado, LED e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: +1 a +10 °C
Consumo: 275 kWh/mês

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf352.webp', true, '2026-12-02T16:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-221-V', 'Vitrine Aquecida Versátil 78 cm EF-221 V', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-221 V', 'Novo', null, '78 x 57 x 112 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Versátil Frilux, modelo EF-221 V. Exposição de produtos aquecidos. Controlador digital, bandejas em inox, LED e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: até 65 °C', 'Garantia de fábrica', 0, '/assets/frilux/ef221.webp', true, '2026-12-02T16:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('EF-222-V', 'Vitrine Aquecida Versátil 123 cm EF-222 V', 'Cocção', 'Vitrines Aquecidas', 'Frilux', 'EF-222 V', 'Novo', null, '123 x 57 x 112 cm', 'até 65 °C • 127 V ou 220 V', 'Vitrine Aquecida Versátil Frilux, modelo EF-222 V. Exposição de produtos aquecidos. Controlador digital, bandejas em inox, LED e vidros temperados. Disponível em 127 V ou 220 V.

Frente: 1230 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: até 65 °C

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/ef221.webp', true, '2026-12-02T16:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-121-V', 'Vitrine Neutra Versátil 123 cm VF-121 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-121 V', 'Novo', null, '123 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Neutra Versátil Frilux, modelo VF-121 V. Exposição de produtos neutros. LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1230 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf123.webp', true, '2026-12-02T16:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-123-V', 'Vitrine Neutra Versátil 178 cm VF-123 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-123 V', 'Novo', null, '178 x 57 x 112 cm', '0 a +8 °C • 127 V ou 220 V', 'Vitrine Neutra Versátil Frilux, modelo VF-123 V. Exposição de produtos neutros. LED, vidros temperados e pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 1780 mm
Lateral: 570 mm
Altura: 1120 mm
Temperatura: 0 a +8 °C', 'Garantia de fábrica', 0, '/assets/frilux/vf123.webp', true, '2026-12-02T16:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-124-V', 'Módulo Versátil (caixa e canto) 78 cm VF-124 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-124 V', 'Novo', null, '78 x 57 x 112 cm', '127 V ou 220 V', 'Módulo Versátil (caixa e canto) Frilux, modelo VF-124 V. Vitrine caixa com gaveta com chave ou módulo de canto. Pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 780 mm
Lateral: 570 mm
Altura: 1120 mm', 'Garantia de fábrica', 0, '/assets/frilux/vf124.webp', true, '2026-12-02T16:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-125-V', 'Módulo Versátil (caixa e canto) 78 cm VF-125 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-125 V', 'Novo', null, '78 x 57 x 47 cm', '127 V ou 220 V', 'Módulo Versátil (caixa e canto) Frilux, modelo VF-125 V. Vitrine caixa com gaveta com chave ou módulo de canto. Pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 780 mm
Lateral: 570 mm
Altura: 470 mm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf124.webp', true, '2026-12-02T16:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-126-V', 'Módulo Versátil (caixa e canto) 78 cm VF-126 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-126 V', 'Novo', null, '78 x 57 x 108 cm', '127 V ou 220 V', 'Módulo Versátil (caixa e canto) Frilux, modelo VF-126 V. Vitrine caixa com gaveta com chave ou módulo de canto. Pés reguláveis. Disponível em 127 V ou 220 V.

Frente: 780 mm
Lateral: 570 mm
Altura: 1080 mm', 'Garantia de fábrica', 0, '/assets/frilux/vf126.webp', true, '2026-12-02T16:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-005-V', 'Estante de Parede para Pães 120 cm VF-005 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-005 V', 'Novo', null, '120 x 53 x 185 cm', '127 V ou 220 V', 'Estante de Parede para Pães Frilux, modelo VF-005 V. Exposição e armazenagem de pães e biscoitos. MDF preto, LED e gavetão para pães. Disponível em 127 V ou 220 V.

Frente: 1200 mm
Lateral: 530 mm
Altura: 1850 mm
Peso: 60 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf006.webp', true, '2026-12-02T16:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-006-V', 'Estante de Parede para Pães 140 cm VF-006 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-006 V', 'Novo', null, '140 x 53 x 185 cm', '127 V ou 220 V', 'Estante de Parede para Pães Frilux, modelo VF-006 V. Exposição e armazenagem de pães e biscoitos. MDF preto, LED e gavetão para pães. Disponível em 127 V ou 220 V.

Frente: 1400 mm
Lateral: 530 mm
Altura: 1850 mm
Peso: 70 kg', 'Garantia de fábrica', 0, '/assets/frilux/vf006.webp', true, '2026-12-02T16:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-007-V', 'Estante de Parede para Pães 160 cm VF-007 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-007 V', 'Novo', null, '160 x 53 x 185 cm', '127 V ou 220 V', 'Estante de Parede para Pães Frilux, modelo VF-007 V. Exposição e armazenagem de pães e biscoitos. MDF preto, LED e gavetão para pães. Disponível em 127 V ou 220 V.

Frente: 1600 mm
Lateral: 530 mm
Altura: 1850 mm
Peso: 80 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf006.webp', true, '2026-12-02T16:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-008-V', 'Estante de Parede para Pães 180 cm VF-008 V', 'Padaria', 'Vitrines e Estantes', 'Frilux', 'VF-008 V', 'Novo', null, '180 x 53 x 185 cm', '127 V ou 220 V', 'Estante de Parede para Pães Frilux, modelo VF-008 V. Exposição e armazenagem de pães e biscoitos. MDF preto, LED e gavetão para pães. Disponível em 127 V ou 220 V.

Frente: 1800 mm
Lateral: 530 mm
Altura: 1850 mm
Peso: 90 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/vf006.webp', true, '2026-12-02T16:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-361', 'Balcão Refrigerado para Carnes e Aves 4 bandejas RF-361', 'Refrigeração', 'Açougue', 'Frilux', 'RF-361', 'Novo', null, '150 x 75 x 133 cm', '4 bandejas • +3 a +10 °C • 127 V ou 220 V', 'Balcão Refrigerado para Carnes e Aves Frilux, modelo RF-361. Exposição de carnes, aves e frios não congelados. Inox 430, placas frias e serpentina, LED e bandejas inox. Disponível em 127 V ou 220 V.

Capacidade: 4 bandejas
Frente: 1500 mm
Lateral: 750 mm
Altura: 1330 mm
Temperatura: +3 a +10 °C
Consumo: 267 kWh/mês
Peso: 117 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf366.webp', true, '2026-12-02T16:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-362', 'Balcão Refrigerado para Carnes e Aves 6 bandejas RF-362', 'Refrigeração', 'Açougue', 'Frilux', 'RF-362', 'Novo', null, '200 x 75 x 133 cm', '6 bandejas • +3 a +10 °C • 127 V ou 220 V', 'Balcão Refrigerado para Carnes e Aves Frilux, modelo RF-362. Exposição de carnes, aves e frios não congelados. Inox 430, placas frias e serpentina, LED e bandejas inox. Disponível em 127 V ou 220 V.

Capacidade: 6 bandejas
Frente: 2000 mm
Lateral: 750 mm
Altura: 1330 mm
Temperatura: +3 a +10 °C
Consumo: 288 kWh/mês
Peso: 146 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf362.webp', true, '2026-12-02T16:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-365', 'Balcão Refrigerado para Carnes e Aves 12 bandejas RF-365', 'Refrigeração', 'Açougue', 'Frilux', 'RF-365', 'Novo', null, '150 x 75 x 133 cm', '12 bandejas • +3 a +10 °C • 127 V ou 220 V', 'Balcão Refrigerado para Carnes e Aves Frilux, modelo RF-365. Exposição de carnes, aves e frios não congelados. Inox 430, placas frias e serpentina, LED e bandejas inox. Disponível em 127 V ou 220 V.

Capacidade: 12 bandejas
Frente: 1500 mm
Lateral: 750 mm
Altura: 1330 mm
Temperatura: +3 a +10 °C
Consumo: 267 kWh/mês
Peso: 117 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf366.webp', true, '2026-12-02T16:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-366', 'Balcão Refrigerado para Carnes e Aves 18 bandejas RF-366', 'Refrigeração', 'Açougue', 'Frilux', 'RF-366', 'Novo', null, '200 x 75 x 133 cm', '18 bandejas • +3 a +10 °C • 127 V ou 220 V', 'Balcão Refrigerado para Carnes e Aves Frilux, modelo RF-366. Exposição de carnes, aves e frios não congelados. Inox 430, placas frias e serpentina, LED e bandejas inox. Disponível em 127 V ou 220 V.

Capacidade: 18 bandejas
Frente: 2000 mm
Lateral: 750 mm
Altura: 1330 mm
Temperatura: +3 a +10 °C
Consumo: 288 kWh/mês
Peso: 146 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf366.webp', true, '2026-12-02T16:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-072-C', 'Balcão Açougue Compact 150 cm RF-072 C', 'Refrigeração', 'Açougue', 'Frilux', 'RF-072 C', 'Novo', null, '150 x 65 x 125 cm', '+3 a +10 °C • 127 V ou 220 V', 'Balcão Açougue Compact Frilux, modelo RF-072 C. Exposição de carnes, aves e frios não congelados. Interno em inox 430, LED, bandejas inox e tendal duplo. Disponível em 127 V ou 220 V.

Frente: 1500 mm
Lateral: 650 mm
Altura: 1250 mm
Temperatura: +3 a +10 °C
Consumo: 267 kWh/mês
Peso: 117 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf072.webp', true, '2026-12-02T16:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-074-C', 'Balcão Açougue Compact 200 cm RF-074 C', 'Refrigeração', 'Açougue', 'Frilux', 'RF-074 C', 'Novo', null, '200 x 65 x 125 cm', '+3 a +10 °C • 127 V ou 220 V', 'Balcão Açougue Compact Frilux, modelo RF-074 C. Exposição de carnes, aves e frios não congelados. Interno em inox 430, LED, bandejas inox e tendal duplo. Disponível em 127 V ou 220 V.

Frente: 2000 mm
Lateral: 650 mm
Altura: 1250 mm
Temperatura: +3 a +10 °C
Consumo: 288 kWh/mês
Peso: 146 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf074.webp', true, '2026-12-02T16:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-005', 'Buffet Pop Quente 03 GNs 1/1 ou 06 GNs 1/2 BF-005', 'Cocção', 'Buffets', 'Frilux', 'BF-005', 'Novo', null, '130 x 108 x 90 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Pop Quente Frilux, modelo BF-005. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1300 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 123 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-006', 'Buffet Pop Quente 04 GNs 1/1 ou 08 GNs 1/2 BF-006', 'Cocção', 'Buffets', 'Frilux', 'BF-006', 'Novo', null, '164 x 108 x 90 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Pop Quente Frilux, modelo BF-006. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1640 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 137 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-007', 'Buffet Pop Quente 05 GNs 1/1 ou 10 GNs 1/2 BF-007', 'Cocção', 'Buffets', 'Frilux', 'BF-007', 'Novo', null, '194 x 108 x 90 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Pop Quente Frilux, modelo BF-007. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 1940 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 155 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-008', 'Buffet Pop Quente 06 GNs 1/1 ou 12 GNs 1/2 BF-008', 'Cocção', 'Buffets', 'Frilux', 'BF-008', 'Novo', null, '224 x 108 x 90 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Pop Quente Frilux, modelo BF-008. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2240 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 180 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-132', 'Buffet Pop Frio 03 GNs 1/1 ou 06 GNs 1/2 RF-132', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-132', 'Novo', null, '130 x 108 x 90 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Pop Frio Frilux, modelo RF-132. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1300 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +2 a +10 °C
Peso: 138 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-133', 'Buffet Pop Frio 04 GNs 1/1 ou 08 GNs 1/2 RF-133', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-133', 'Novo', null, '164 x 108 x 90 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Pop Frio Frilux, modelo RF-133. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1640 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +2 a +10 °C
Peso: 152 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-134', 'Buffet Pop Frio 05 GNs 1/1 ou 10 GNs 1/2 RF-134', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-134', 'Novo', null, '194 x 108 x 90 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Pop Frio Frilux, modelo RF-134. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 1940 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +2 a +10 °C
Peso: 170 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-135', 'Buffet Pop Frio 06 GNs 1/1 ou 12 GNs 1/2 RF-135', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-135', 'Novo', null, '224 x 108 x 90 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Pop Frio Frilux, modelo RF-135. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2240 mm
Lateral: 1080 mm
Altura: 900/1400 mm
Temperatura: +2 a +10 °C
Peso: 200 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-011', 'Buffet Pop Módulo para balança VF-011', 'Cocção', 'Buffets', 'Frilux', 'VF-011', 'Novo', null, '87 x 87 x 90 cm', 'para balança', 'Buffet Pop Módulo Frilux, modelo VF-011. Módulo de apoio para buffet. 

Capacidade: para balança
Frente: 870 mm
Lateral: 870 mm
Altura: 900 mm
Peso: 77 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-012', 'Buffet Pop Módulo para talheres VF-012', 'Cocção', 'Buffets', 'Frilux', 'VF-012', 'Novo', null, '87 x 87 x 90 cm', 'para talheres', 'Buffet Pop Módulo Frilux, modelo VF-012. Módulo de apoio para buffet. 

Capacidade: para talheres
Frente: 870 mm
Lateral: 870 mm
Altura: 900 mm
Peso: 65 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfpop.webp', true, '2026-12-02T16:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-001', 'Buffet Luxo Quente 03 GNs 1/1 ou 06 GNs 1/2 BF-001', 'Cocção', 'Buffets', 'Frilux', 'BF-001', 'Novo', null, '130 x 110 x 85 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Luxo Quente Frilux, modelo BF-001. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1300 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 123 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-002', 'Buffet Luxo Quente 04 GNs 1/1 ou 08 GNs 1/2 BF-002', 'Cocção', 'Buffets', 'Frilux', 'BF-002', 'Novo', null, '165 x 110 x 85 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Luxo Quente Frilux, modelo BF-002. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1650 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 137 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-003', 'Buffet Luxo Quente 05 GNs 1/1 ou 10 GNs 1/2 BF-003', 'Cocção', 'Buffets', 'Frilux', 'BF-003', 'Novo', null, '194 x 110 x 85 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Luxo Quente Frilux, modelo BF-003. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 1940 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 155 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-004', 'Buffet Luxo Quente 06 GNs 1/1 ou 12 GNs 1/2 BF-004', 'Cocção', 'Buffets', 'Frilux', 'BF-004', 'Novo', null, '224 x 110 x 85 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Luxo Quente Frilux, modelo BF-004. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2240 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 180 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-126', 'Buffet Luxo Frio 03 GNs 1/1 ou 06 GNs 1/2 RF-126', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-126', 'Novo', null, '130 x 110 x 85 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Luxo Frio Frilux, modelo RF-126. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1300 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +2 a +10 °C
Peso: 138 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-127', 'Buffet Luxo Frio 04 GNs 1/1 ou 08 GNs 1/2 RF-127', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-127', 'Novo', null, '165 x 110 x 85 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Luxo Frio Frilux, modelo RF-127. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1650 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +2 a +10 °C
Peso: 152 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-128', 'Buffet Luxo Frio 05 GNs 1/1 ou 10 GNs 1/2 RF-128', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-128', 'Novo', null, '194 x 110 x 85 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Luxo Frio Frilux, modelo RF-128. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 1940 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +2 a +10 °C
Peso: 170 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-129', 'Buffet Luxo Frio 06 GNs 1/1 ou 12 GNs 1/2 RF-129', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-129', 'Novo', null, '224 x 110 x 85 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Luxo Frio Frilux, modelo RF-129. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Vidro curvo e rodízios com trava. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2240 mm
Lateral: 1100 mm
Altura: 850/1450 mm
Temperatura: +2 a +10 °C
Peso: 200 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-009', 'Buffet Luxo Módulo para balança VF-009', 'Cocção', 'Buffets', 'Frilux', 'VF-009', 'Novo', null, '85 x 90 x 85 cm', 'para balança', 'Buffet Luxo Módulo Frilux, modelo VF-009. Módulo de apoio para buffet. 

Capacidade: para balança
Frente: 850 mm
Lateral: 900 mm
Altura: 850 mm
Peso: 77 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-010', 'Buffet Luxo Módulo para talheres VF-010', 'Cocção', 'Buffets', 'Frilux', 'VF-010', 'Novo', null, '75 x 80 x 85 cm', 'para talheres', 'Buffet Luxo Módulo Frilux, modelo VF-010. Módulo de apoio para buffet. 

Capacidade: para talheres
Frente: 750 mm
Lateral: 800 mm
Altura: 850 mm
Peso: 65 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfluxo.webp', true, '2026-12-02T16:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-001-V', 'Buffet Versátil Quente 03 GNs 1/1 ou 06 GNs 1/2 BF-001 V', 'Cocção', 'Buffets', 'Frilux', 'BF-001 V', 'Novo', null, '132 x 90 x 90 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Versátil Quente Frilux, modelo BF-001 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1320 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 123 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-002-V', 'Buffet Versátil Quente 04 GNs 1/1 ou 08 GNs 1/2 BF-002 V', 'Cocção', 'Buffets', 'Frilux', 'BF-002 V', 'Novo', null, '168 x 90 x 90 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Versátil Quente Frilux, modelo BF-002 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1680 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +40 a +90 °C
Consumo: 2 kWh/hora
Peso: 137 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-003-V', 'Buffet Versátil Quente 05 GNs 1/1 ou 10 GNs 1/2 BF-003 V', 'Cocção', 'Buffets', 'Frilux', 'BF-003 V', 'Novo', null, '200 x 90 x 90 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Versátil Quente Frilux, modelo BF-003 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 2000 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 155 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('BF-004-V', 'Buffet Versátil Quente 06 GNs 1/1 ou 12 GNs 1/2 BF-004 V', 'Cocção', 'Buffets', 'Frilux', 'BF-004 V', 'Novo', null, '232 x 90 x 90 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +40 a +90 °C • 220 V', 'Buffet Versátil Quente Frilux, modelo BF-004 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2320 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +40 a +90 °C
Consumo: 4 kWh/hora
Peso: 180 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-126-V', 'Buffet Versátil Frio 03 GNs 1/1 ou 06 GNs 1/2 RF-126 V', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-126 V', 'Novo', null, '132 x 90 x 90 cm', '03 GNs 1/1 ou 06 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Versátil Frio Frilux, modelo RF-126 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 03 GNs 1/1 ou 06 GNs 1/2
Frente: 1320 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +2 a +10 °C
Peso: 138 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-127-V', 'Buffet Versátil Frio 04 GNs 1/1 ou 08 GNs 1/2 RF-127 V', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-127 V', 'Novo', null, '168 x 90 x 90 cm', '04 GNs 1/1 ou 08 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Versátil Frio Frilux, modelo RF-127 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 04 GNs 1/1 ou 08 GNs 1/2
Frente: 1680 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +2 a +10 °C
Peso: 152 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-128-V', 'Buffet Versátil Frio 05 GNs 1/1 ou 10 GNs 1/2 RF-128 V', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-128 V', 'Novo', null, '200 x 90 x 90 cm', '05 GNs 1/1 ou 10 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Versátil Frio Frilux, modelo RF-128 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2
Frente: 2000 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +2 a +10 °C
Peso: 170 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-129-V', 'Buffet Versátil Frio 06 GNs 1/1 ou 12 GNs 1/2 RF-129 V', 'Refrigeração', 'Buffets Frios', 'Frilux', 'RF-129 V', 'Novo', null, '232 x 90 x 90 cm', '06 GNs 1/1 ou 12 GNs 1/2 • +2 a +10 °C • 220 V', 'Buffet Versátil Frio Frilux, modelo RF-129 V. Tampo em MDF, vidro curvo, LED, rodízios com trava, banho-maria (quente) ou pista fria. Cubas não inclusas. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2
Frente: 2320 mm
Lateral: 900 mm
Altura: 900/1500 mm
Temperatura: +2 a +10 °C
Peso: 200 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-009-V', 'Buffet Versátil Módulo para balança VF-009 V', 'Cocção', 'Buffets', 'Frilux', 'VF-009 V', 'Novo', null, '70 x 90 x 90 cm', 'para balança', 'Buffet Versátil Módulo Frilux, modelo VF-009 V. Módulo de apoio para buffet. 

Capacidade: para balança
Frente: 700 mm
Lateral: 900 mm
Altura: 900 mm
Peso: 77 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('VF-010-V', 'Buffet Versátil Módulo para talheres VF-010 V', 'Cocção', 'Buffets', 'Frilux', 'VF-010 V', 'Novo', null, '70 x 90 x 90 cm', 'para talheres', 'Buffet Versátil Módulo Frilux, modelo VF-010 V. Módulo de apoio para buffet. 

Capacidade: para talheres
Frente: 700 mm
Lateral: 900 mm
Altura: 900 mm
Peso: 65 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/bfver.webp', true, '2026-12-02T16:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-130', 'Buffet Conjugado Quente e Frio 05 GNs 1/1 ou 10 GNs 1/2 + 06 GNs 1/2 RF-130', 'Cocção', 'Buffets', 'Frilux', 'RF-130', 'Novo', null, '194 x 110 x 85 cm', '05 GNs 1/1 ou 10 GNs 1/2 + 06 GNs 1/2 • +40 a +90 °C e +2 a +10 °C • 220 V', 'Buffet Conjugado Quente e Frio Frilux, modelo RF-130. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Pista fria na parte superior. Disponível somente em 220 V.

Capacidade: 05 GNs 1/1 ou 10 GNs 1/2 + 06 GNs 1/2
Frente: 1940 mm
Lateral: 1100 mm
Altura: 850/1250/1600 mm
Temperatura: +40 a +90 °C e +2 a +10 °C
Peso: 175 kg', 'Garantia de fábrica', 0, '/assets/frilux/rf130.webp', true, '2026-12-02T16:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('RF-131', 'Buffet Conjugado Quente e Frio 06 GNs 1/1 ou 12 GNs 1/2 + 07 GNs 1/2 RF-131', 'Cocção', 'Buffets', 'Frilux', 'RF-131', 'Novo', null, '224 x 110 x 85 cm', '06 GNs 1/1 ou 12 GNs 1/2 + 07 GNs 1/2 • +40 a +90 °C e +2 a +10 °C • 220 V', 'Buffet Conjugado Quente e Frio Frilux, modelo RF-131. Tampo em granito verde Bahia, iluminação LED, banho-maria (quente) ou pista fria. Cubas não inclusas. Pista fria na parte superior. Disponível somente em 220 V.

Capacidade: 06 GNs 1/1 ou 12 GNs 1/2 + 07 GNs 1/2
Frente: 2240 mm
Lateral: 1100 mm
Altura: 850/1250/1600 mm
Temperatura: +40 a +90 °C e +2 a +10 °C
Peso: 205 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/frilux/rf130.webp', true, '2026-12-02T16:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MPA-30', 'Multiprocessador de Alimentos 30 cm Copa Metal MPA-30', 'Preparação', 'Processadores', 'Copa Metal', 'MPA-30', 'Novo', null, '35 x 58 x 63 cm', '127 ou 220 V • motor 1/2 cv • 250 kg/h', 'Multiprocessador de alimentos Copa Metal em aço inox, com balde de alumínio de 6 L e discos para fatiar, desfiar e ralar (7 discos opcionais).

Tensão: 127 ou 220 V (opcional bivolt)
Motor: 1/2 cv monofásico, 1750 rpm
Consumo: 0,368 kW/h
Dimensões (L x A x P): 350 x 580 x 630 mm
Peso: 28 kg
Produção: 250 kg/h
Rotação do disco: 365 rpm
Bocais: 125 mm e 48 mm', 'Garantia de fábrica', 0, '/assets/copametal/mpa30.webp', true, '2026-12-02T16:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPM-390', 'Cilindro Profissional 390 mm de Mesa Monofásico Copa Metal CPM-390', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPM-390', 'Novo', null, '77 x 51 x 81 cm', '127 ou 220 V • 1,5 cv monofásico • 7 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço carbono e pintura eletrostática.

Tensão: 127 ou 220 V
Motor: 1,5 cv monofásico
Consumo: 1,10 kW/h
Dimensões (L x A x P): 770 x 510 x 810 mm
Peso: 87 kg
Capacidade de massa: 7 kg
Rotação do rolo: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-mesa.webp', true, '2026-12-02T16:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPT-390', 'Cilindro Profissional 390 mm de Mesa Trifásico Copa Metal CPT-390', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPT-390', 'Novo', null, '77 x 51 x 81 cm', '220 ou 380 V • 1,5 cv trifásico • 7 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço carbono e pintura eletrostática.

Tensão: 220 ou 380 V
Motor: 1,5 cv trifásico
Consumo: 1,10 kW/h
Dimensões (L x A x P): 770 x 510 x 810 mm
Peso: 87 kg
Capacidade de massa: 7 kg
Rotação do rolo: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-mesa.webp', true, '2026-12-02T16:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPM-500', 'Cilindro Profissional 500 mm Monofásico Copa Metal CPM-500', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPM-500', 'Novo', null, '92 x 160 x 130 cm', '220 V • 2 x 1,5 cv monofásico • 15 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço carbono e pintura eletrostática.

Tensão: 220 V
Motor: 2 x 1,5 cv monofásico
Consumo: 2,2 kW/h
Dimensões (L x A x P): 920 x 1600 x 1300 mm
Peso: 172 kg
Capacidade de massa: 15 kg
Rotação do rolo: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-pe.webp', true, '2026-12-02T16:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPT-500', 'Cilindro Profissional 500 mm Trifásico Copa Metal CPT-500', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPT-500', 'Novo', null, '92 x 160 x 130 cm', '220 ou 380 V • 2 x 1,5 cv trifásico • 15 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço carbono e pintura eletrostática.

Tensão: 220 ou 380 V
Motor: 2 x 1,5 cv trifásico
Consumo: 2,2 kW/h
Dimensões (L x A x P): 920 x 1600 x 1300 mm
Peso: 172 kg
Capacidade de massa: 15 kg
Rotação do rolo: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-pe.webp', true, '2026-12-02T16:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPTS-600', 'Cilindro Profissional Super 600 Trifásico Copa Metal CPTS-600', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPTS-600', 'Novo', null, '103 x 182 x 142 cm', '220 ou 380 V • 2 x 2 cv • 40 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço carbono e pintura eletrostática.

Tensão: 220 ou 380 V
Motor: 2 x 2 cv
Consumo: 2,9 kW/h
Dimensões (L x A x P): 1030 x 1820 x 1420 mm
Peso: 210 kg
Capacidade de massa: 40 kg
Rotação do rolo: 173 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-pe.webp', true, '2026-12-02T16:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CPTSI-600', 'Cilindro Profissional Super 600 Trifásico Estrutura Inox Copa Metal CPTSI-600', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CPTSI-600', 'Novo', null, '103 x 182 x 142 cm', '220 ou 380 V • 2 x 2 cv trifásico • 40 kg', 'Cilindro profissional Copa Metal para panificação, com bica em inox, estrutura em aço inox e pintura eletrostática.

Tensão: 220 ou 380 V
Motor: 2 x 2 cv trifásico
Consumo: 2,9 kW/h
Dimensões (L x A x P): 1030 x 1820 x 1420 mm
Peso: 210 kg
Capacidade de massa: 40 kg
Rotação do rolo: 173 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/cil-pe.webp', true, '2026-12-02T16:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CMP-300', 'Cilindro Comercial Micro 300 Pintado Copa Metal CMP-300', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CMP-300', 'Novo', null, '57 x 45 x 50 cm', '127 ou 220 V • 1/2 cv monofásico • 1 kg', 'Cilindro Comercial Micro 300 Pintado Copa Metal, com rolo e bica em aço inox e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 570 x 450 x 500 mm
Peso: 33 kg
Capacidade de massa: 1 kg
Rotação do rolo: 118 rpm', 'Garantia de fábrica', 0, '/assets/copametal/cmp300.webp', true, '2026-12-02T17:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CMI-200', 'Cilindro Micro 200 Pintado Copa Metal CMI-200', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'CMI-200', 'Novo', null, '42 x 35 x 36 cm', '127 ou 220 V • 1/4 cv monofásico • 0,3 kg', 'Cilindro Micro 200 Pintado Copa Metal, com rolo e bica em aço inox e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/4 cv monofásico
Consumo: 0,18 kW/h
Dimensões (L x A x P): 420 x 350 x 360 mm
Peso: 25 kg
Capacidade de massa: 0,3 kg
Rotação do rolo: 118 rpm', 'Garantia de fábrica', 0, '/assets/copametal/cmi200.webp', true, '2026-12-02T17:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MS-300', 'Modeladora de Pães Super 300 Copa Metal MS-300', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'MS-300', 'Novo', null, '67 x 56 x 74 cm', '127 ou 220 V • motor 1/2 cv • pães até 500 g', 'Modeladora de pães Copa Metal, com rolo em aço inox, esteira de feltro e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 670 x 560 x 740 mm
Peso: 67 kg
Capacidade: pães até 500 g

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/ms.webp', true, '2026-12-02T17:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MS-400', 'Modeladora de Pães Super 400 Copa Metal MS-400', 'Padaria', 'Cilindros e Modeladoras', 'Copa Metal', 'MS-400', 'Novo', null, '77 x 56 x 74 cm', '127 ou 220 V • motor 1/2 cv • pães até 700 g', 'Modeladora de pães Copa Metal, com rolo em aço inox, esteira de feltro e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 770 x 560 x 740 mm
Peso: 85 kg
Capacidade: pães até 700 g

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/ms.webp', true, '2026-12-02T17:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-BBI-12', 'Batedeira Planetária 12 Litros Copa Metal BBI-12', 'Padaria', 'Batedeiras', 'Copa Metal', 'BBI-12', 'Novo', null, '37 x 55 x 73 cm', '127 ou 220 V • motor 1/2 cv • 12 L', 'Batedeira planetária Copa Metal com cuba inox de 12 L, raquete e gancho em alumínio e globo em inox.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 370 x 550 x 730 mm
Peso: 44 kg
Rotação do batedor: 80 a 230 rpm', 'Garantia de fábrica', 0, '/assets/copametal/bbi12.webp', true, '2026-12-02T17:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MRM-25-220V', 'Misturadora Rápida 25 kg 1 velocidade 220 V Monofásico Copa Metal MRM-25-220V', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'MRM-25-220V', 'Novo', null, '50 x 73 x 80 cm', '220 V • 3 cv monofásico • 25 kg', 'Misturadora rápida de massas Copa Metal, com balde em alumínio e estrutura em aço carbono.

Tensão: 220 V
Motor: 3 cv monofásico
Consumo: 2,20 kW/h
Dimensões (L x A x P): 500 x 730 x 800 mm
Peso: 100 kg
Capacidade de massa: 25 kg
Velocidades: 1
Rotação do batedor: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mist.webp', true, '2026-12-02T17:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MRT-25-220V', 'Misturadora Rápida 25 kg 1 velocidade 220 V Trifásico Copa Metal MRT-25-220V', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'MRT-25-220V', 'Novo', null, '50 x 73 x 80 cm', '220 V • 3 cv trifásico • 25 kg', 'Misturadora rápida de massas Copa Metal, com balde em alumínio e estrutura em aço carbono.

Tensão: 220 V
Motor: 3 cv trifásico
Consumo: 2,20 kW/h
Dimensões (L x A x P): 500 x 730 x 800 mm
Peso: 100 kg
Capacidade de massa: 25 kg
Velocidades: 1
Rotação do batedor: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mist.webp', true, '2026-12-02T17:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MRT-25-380V', 'Misturadora Rápida 25 kg 1 velocidade 380 V Trifásico Copa Metal MRT-25-380V', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'MRT-25-380V', 'Novo', null, '50 x 73 x 80 cm', '380 V • 3 cv trifásico • 25 kg', 'Misturadora rápida de massas Copa Metal, com balde em alumínio e estrutura em aço carbono.

Tensão: 380 V
Motor: 3 cv trifásico
Consumo: 2,20 kW/h
Dimensões (L x A x P): 500 x 730 x 800 mm
Peso: 100 kg
Capacidade de massa: 25 kg
Velocidades: 1
Rotação do batedor: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mist.webp', true, '2026-12-02T17:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MRT-25-380-3', 'Misturadora Rápida 25 kg 3 velocidades 220/380 V Trifásico Copa Metal MRT-25-380-3', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'MRT-25-380-3', 'Novo', null, '50 x 73 x 80 cm', '220/380 V • 3 cv trifásico • 25 kg', 'Misturadora rápida de massas Copa Metal, com balde em alumínio e estrutura em aço carbono.

Tensão: 220/380 V
Motor: 3 cv trifásico
Consumo: 2,20 kW/h
Dimensões (L x A x P): 500 x 730 x 800 mm
Peso: 100 kg
Capacidade de massa: 25 kg
Velocidades: 3
Rotação do batedor: 240 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mist.webp', true, '2026-12-02T17:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ASR-07', 'Amassadeira Semi-Rápida Basculante 7 kg Copa Metal ASR-07', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'ASR-07', 'Novo', null, '54 x 56 x 39 cm', '127 ou 220 V • motor 1/2 cv • 7 kg', 'Amassadeira semi-rápida basculante Copa Metal, com caçamba em aço inox e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 540 x 560 x 390 mm
Peso: 33 kg
Capacidade de massa: 7 kg
Rotação dos batedores: 80 a 100 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/asr.webp', true, '2026-12-02T17:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ASR-15', 'Amassadeira Semi-Rápida Basculante 15 kg Copa Metal ASR-15', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'ASR-15', 'Novo', null, '54 x 61 x 39 cm', '127 ou 220 V • motor 1/2 cv • 15 kg', 'Amassadeira semi-rápida basculante Copa Metal, com caçamba em aço inox e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 540 x 610 x 390 mm
Peso: 35 kg
Capacidade de massa: 15 kg
Rotação dos batedores: 80 a 100 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/asr.webp', true, '2026-12-02T17:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ASR-25', 'Amassadeira Semi-Rápida Basculante 25 kg Copa Metal ASR-25', 'Padaria', 'Masseiras e Misturadoras', 'Copa Metal', 'ASR-25', 'Novo', null, '73 x 79 x 79 cm', '127 ou 220 V • motor 1/2 cv • 25 kg', 'Amassadeira semi-rápida basculante Copa Metal, com caçamba em aço inox e estrutura em aço carbono.

Tensão: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo: 0,37 kW/h
Dimensões (L x A x P): 730 x 790 x 790 mm
Peso: 55 kg
Capacidade de massa: 25 kg
Rotação dos batedores: 80 a 100 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/asr.webp', true, '2026-12-02T17:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTG-5', 'Forno Turbo a Gás 5 Esteiras Copa Metal FTG-5', 'Cocção', 'Fornos', 'Copa Metal', 'FTG-5', 'Novo', null, '94 x 149 x 131 cm', 'Gás • motor 127 ou 220 V • 125 pães', 'Forno turbo a gás Copa Metal para panificação, com porta em inox e vidro temperado.

Tensão do motor: 127 ou 220 V
Motor: 1/4 cv monofásico
Consumo elétrico: 0,18 kW/h
Consumo de gás: 1,00 kg/h
Dimensões (L x A x P): 940 x 1490 x 1310 mm
Peso: 100 kg
Capacidade: 5 esteiras, 125 pães

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-5', 'Forno Turbo Elétrico 5 Esteiras Copa Metal FTE-5', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-5', 'Novo', null, '', '220 ou 380 V trifásico • 5 esteiras', 'Forno turbo elétrico Copa Metal para panificação. Confirme medidas e potência antes da compra.

Tensão: 220 ou 380 V
Motor: 1/4 cv trifásico
Capacidade: 5 esteiras

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:13:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTG-8', 'Forno Turbo a Gás 8 Esteiras Copa Metal FTG-8', 'Cocção', 'Fornos', 'Copa Metal', 'FTG-8', 'Novo', null, '95 x 194 x 132 cm', 'Gás • motor 127 ou 220 V • 200 pães', 'Forno turbo a gás Copa Metal para panificação, com porta em inox e vidro temperado.

Tensão do motor: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo elétrico: 0,37 kW/h
Consumo de gás: 1,40 kg/h
Dimensões (L x A x P): 950 x 1940 x 1320 mm
Peso: 112 kg
Capacidade: 8 esteiras, 200 pães

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:14:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-8', 'Forno Turbo Elétrico 8 Esteiras Copa Metal FTE-8', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-8', 'Novo', null, '', '220 ou 380 V trifásico • 8 esteiras', 'Forno turbo elétrico Copa Metal para panificação. Confirme medidas e potência antes da compra.

Tensão: 220 ou 380 V
Motor: 1/2 cv trifásico
Capacidade: 8 esteiras

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:15:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTG-10', 'Forno Turbo a Gás 10 Esteiras Copa Metal FTG-10', 'Cocção', 'Fornos', 'Copa Metal', 'FTG-10', 'Novo', null, '95 x 194 x 132 cm', 'Gás • motor 127 ou 220 V • 250 pães', 'Forno turbo a gás Copa Metal para panificação, com porta em inox e vidro temperado.

Tensão do motor: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo elétrico: 0,37 kW/h
Consumo de gás: 1,80 kg/h
Dimensões (L x A x P): 950 x 1940 x 1320 mm
Peso: 114 kg
Capacidade: 10 esteiras, 250 pães

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:16:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-10', 'Forno Turbo Elétrico 10 Esteiras Copa Metal FTE-10', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-10', 'Novo', null, '', '220 ou 380 V trifásico • 10 esteiras', 'Forno turbo elétrico Copa Metal para panificação. Confirme medidas e potência antes da compra.

Tensão: 220 ou 380 V
Motor: 1/2 cv trifásico
Capacidade: 10 esteiras

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:17:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTG-12', 'Forno Turbo a Gás 12 Esteiras Copa Metal FTG-12', 'Cocção', 'Fornos', 'Copa Metal', 'FTG-12', 'Novo', null, '95 x 194 x 132 cm', 'Gás • motor 127 ou 220 V • 300 pães', 'Forno turbo a gás Copa Metal para panificação, com porta em inox e vidro temperado.

Tensão do motor: 127 ou 220 V
Motor: 1/2 cv monofásico
Consumo elétrico: 0,37 kW/h
Consumo de gás: 2,20 kg/h
Dimensões (L x A x P): 950 x 1940 x 1320 mm
Peso: 116 kg
Capacidade: 12 esteiras, 300 pães

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:18:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-12', 'Forno Turbo Elétrico 12 Esteiras Copa Metal FTE-12', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-12', 'Novo', null, '', '220 ou 380 V trifásico • 12 esteiras', 'Forno turbo elétrico Copa Metal para panificação. Confirme medidas e potência antes da compra.

Tensão: 220 ou 380 V
Motor: 1/2 cv trifásico
Capacidade: 12 esteiras

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/turbo.webp', true, '2026-12-02T17:19:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ARMA-20', 'Armário de Pão para 20 Esteiras Copa Metal ARMA-20', 'Padaria', 'Fermentação e Armários', 'Copa Metal', 'ARMA-20', 'Novo', null, '64 x 195 x 75 cm', '20 esteiras • 500 pães', 'Armário de Pão para 20 Esteiras Copa Metal, em aço carbono e metalon, com pintura eletrostática.

Dimensões (L x A x P): 640 x 1950 x 750 mm
Peso: 55 kg
Capacidade: 500 pães', 'Garantia de fábrica', 0, '/assets/copametal/arma.webp', true, '2026-12-02T17:20:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ESQU-020', 'Esqueleto de Armário de Pão para 20 Esteiras Copa Metal ESQU-020', 'Padaria', 'Fermentação e Armários', 'Copa Metal', 'ESQU-020', 'Novo', null, '64 x 195 x 75 cm', '20 esteiras • 500 pães', 'Esqueleto de Armário de Pão para 20 Esteiras Copa Metal, em metalon, com pintura eletrostática.

Dimensões (L x A x P): 640 x 1950 x 750 mm
Peso: 35 kg
Capacidade: 500 pães', 'Garantia de fábrica', 0, '/assets/copametal/esqu.webp', true, '2026-12-02T17:21:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MTI-070', 'Mesa Tampo Inox 0,70 x 0,70 m Copa Metal MTI-070', 'Mobiliário Inox', 'Mesas e Bancadas', 'Copa Metal', 'MTI-070', 'Novo', null, '70 x 81,3 x 70 cm', 'Tampo inox • até 150 kg', 'Mesa de trabalho Copa Metal com tampo em aço inox e estrutura em aço carbono ou inox.

Dimensões (L x A x P): 700 x 813 x 700 mm
Peso: 18 kg
Capacidade de carga: 150 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mesa.webp', true, '2026-12-02T17:22:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MTI-120', 'Mesa Tampo Inox 1,20 x 0,70 m Copa Metal MTI-120', 'Mobiliário Inox', 'Mesas e Bancadas', 'Copa Metal', 'MTI-120', 'Novo', null, '120 x 81,3 x 70 cm', 'Tampo inox • até 140 kg', 'Mesa de trabalho Copa Metal com tampo em aço inox e estrutura em aço carbono ou inox.

Dimensões (L x A x P): 1200 x 813 x 700 mm
Peso: 21 kg
Capacidade de carga: 140 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mesa.webp', true, '2026-12-02T17:23:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MTI-150', 'Mesa Tampo Inox 1,50 x 0,70 m Copa Metal MTI-150', 'Mobiliário Inox', 'Mesas e Bancadas', 'Copa Metal', 'MTI-150', 'Novo', null, '150 x 81,3 x 70 cm', 'Tampo inox • até 130 kg', 'Mesa de trabalho Copa Metal com tampo em aço inox e estrutura em aço carbono ou inox.

Dimensões (L x A x P): 1500 x 813 x 700 mm
Peso: 25 kg
Capacidade de carga: 130 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mesa.webp', true, '2026-12-02T17:24:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-MTI-180', 'Mesa Tampo Inox 1,80 x 0,70 m Copa Metal MTI-180', 'Mobiliário Inox', 'Mesas e Bancadas', 'Copa Metal', 'MTI-180', 'Novo', null, '180 x 81,3 x 70 cm', 'Tampo inox • até 120 kg', 'Mesa de trabalho Copa Metal com tampo em aço inox e estrutura em aço carbono ou inox.

Dimensões (L x A x P): 1800 x 813 x 700 mm
Peso: 30 kg
Capacidade de carga: 120 kg

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/mesa.webp', true, '2026-12-02T17:25:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-SD-60', 'Sanduicheira a Gás 60 sem Prensa Copa Metal SD-60', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'SD-60', 'Novo', null, '60 x 9 x 37 cm', 'Gás • 1 queimador(es) • sem prensa', 'Sanduicheira a gás Copa Metal, com estrutura em aço carbono e pintura eletrostática.

Consumo de gás: 0,29 kg/h
Dimensões (L x A x P): 600 x 90 x 370 mm
Peso: 8 kg
Queimadores: 1

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/sd60.webp', true, '2026-12-02T17:26:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-SDP-70', 'Sanduicheira a Gás 70 com Prensa Copa Metal SDP-70', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'SDP-70', 'Novo', null, '70 x 14 x 39 cm', 'Gás • 2 queimador(es) • com prensa', 'Sanduicheira a gás Copa Metal, com estrutura em aço carbono e pintura eletrostática.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 700 x 140 x 390 mm
Peso: 9 kg
Queimadores: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/sdp.webp', true, '2026-12-02T17:27:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-SDP-90', 'Sanduicheira a Gás 90 com Prensa Copa Metal SDP-90', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'SDP-90', 'Novo', null, '90 x 14 x 37 cm', 'Gás • 2 queimador(es) • com prensa', 'Sanduicheira a gás Copa Metal, com estrutura em aço carbono e pintura eletrostática.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 900 x 140 x 370 mm
Peso: 10 kg
Queimadores: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/sdp.webp', true, '2026-12-02T17:28:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-SD-100', 'Sanduicheira a Gás 1,00 m sem Prensa Copa Metal SD-100', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'SD-100', 'Novo', null, '100 x 9 x 38 cm', 'Gás • 2 queimador(es) • sem prensa', 'Sanduicheira a gás Copa Metal, com estrutura em aço carbono e pintura eletrostática.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 1000 x 90 x 380 mm
Peso: 11 kg
Queimadores: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/sd100.webp', true, '2026-12-02T17:29:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-SD-120', 'Sanduicheira a Gás 1,20 m sem Prensa Copa Metal SD-120', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'SD-120', 'Novo', null, '120 x 9 x 38 cm', 'Gás • 2 queimador(es) • sem prensa', 'Sanduicheira a gás Copa Metal, com estrutura em aço carbono e pintura eletrostática.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 1200 x 90 x 380 mm
Peso: 10 kg
Queimadores: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/sd100.webp', true, '2026-12-02T17:30:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-500-40-5', 'Chapeira a Gás 500 x 400 mm Sem Prensa Copa Metal CH-500-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-500-40-5', 'Novo', null, '50 x 25 x 48 cm', 'Chapa 5 mm • 1 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,29 kg/h
Dimensões (L x A x P): 500 x 250 x 480 mm
Peso: 20 kg
Queimadores: 1
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:31:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-700-40-5', 'Chapeira a Gás 700 x 400 mm Sem Prensa Copa Metal CH-700-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-700-40-5', 'Novo', null, '70 x 25 x 48 cm', 'Chapa 5 mm • 2 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 700 x 250 x 480 mm
Peso: 40 kg
Queimadores: 2
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:32:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-700-50-5', 'Chapeira a Gás 700 x 500 mm Sem Prensa Copa Metal CH-700-50-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-700-50-5', 'Novo', null, '70 x 25 x 48 cm', 'Chapa 5 mm • 2 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,58 kg/h
Dimensões (L x A x P): 700 x 250 x 480 mm
Peso: 42 kg
Queimadores: 2
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:33:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-900-40-5', 'Chapeira a Gás 900 x 400 mm Sem Prensa Copa Metal CH-900-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-900-40-5', 'Novo', null, '90 x 25 x 48 cm', 'Chapa 5 mm • 3 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,86 kg/h
Dimensões (L x A x P): 900 x 250 x 480 mm
Peso: 50 kg
Queimadores: 3
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:34:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CHP-900-40-5', 'Chapeira a Gás 900 x 400 mm Com Prensa Copa Metal CHP-900-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CHP-900-40-5', 'Novo', null, '90 x 25 x 48 cm', 'Chapa 5 mm • 3 queimador(es) • com prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,86 kg/h
Dimensões (L x A x P): 900 x 250 x 480 mm
Peso: 53 kg
Queimadores: 3
Prensa: inox

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:35:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-900-50-5', 'Chapeira a Gás 900 x 500 mm Sem Prensa Copa Metal CH-900-50-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-900-50-5', 'Novo', null, '90 x 25 x 58 cm', 'Chapa 5 mm • 3 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 0,86 kg/h
Dimensões (L x A x P): 900 x 250 x 580 mm
Peso: 53 kg
Queimadores: 3
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:36:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-1100-40-5', 'Chapeira a Gás 1100 x 400 mm Sem Prensa Copa Metal CH-1100-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-1100-40-5', 'Novo', null, '110 x 25 x 48 cm', 'Chapa 5 mm • 4 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 1,16 kg/h
Dimensões (L x A x P): 1100 x 250 x 480 mm
Peso: 60 kg
Queimadores: 4
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:37:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CHP-1100-40-5', 'Chapeira a Gás 1100 x 400 mm Com Prensa Copa Metal CHP-1100-40-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CHP-1100-40-5', 'Novo', null, '110 x 25 x 48 cm', 'Chapa 5 mm • 4 queimador(es) • com prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 1,16 kg/h
Dimensões (L x A x P): 1100 x 250 x 480 mm
Peso: 63 kg
Queimadores: 4
Prensa: inox

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:38:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-CH-1100-50-5', 'Chapeira a Gás 1100 x 500 mm Sem Prensa Copa Metal CH-1100-50-5', 'Cocção', 'Chapas, Sanduicheiras e Churrasqueiras', 'Copa Metal', 'CH-1100-50-5', 'Novo', null, '110 x 25 x 58 cm', 'Chapa 5 mm • 4 queimador(es) • sem prensa', 'Chapeira a gás Copa Metal com chapa de 5 mm e estrutura em aço carbono.

Consumo de gás: 1,16 kg/h
Dimensões (L x A x P): 1100 x 250 x 580 mm
Peso: 63 kg
Queimadores: 4
Prensa: não possui

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/chapa.webp', true, '2026-12-02T17:39:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-70', 'Engenho para Cana 70 Manual Copa Metal ECI-70', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-70', 'Novo', null, '29 x 35 x 58 cm', 'manual • 70 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: manual
Dimensões (L x A x P): 290 x 350 x 580 mm
Peso: 12 kg
Produção: 70 litros/h', 'Garantia de fábrica', 0, '/assets/copametal/eci70.webp', true, '2026-12-02T17:40:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-105', 'Engenho para Cana 105 sem Motor Copa Metal ECI-105', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-105', 'Novo', null, '43 x 64 x 81 cm', 'sem motor • 105 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: sem motor
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 50 kg
Produção: 105 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/eci.webp', true, '2026-12-02T17:41:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-105-E', 'Engenho para Cana 105 com Motor Elétrico Copa Metal ECI-105', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-105', 'Novo', null, '43 x 64 x 81 cm', 'motor elétrico 1 cv • 105 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: motor elétrico 1 cv
Tensão: 127 ou 220 V
Consumo: 0,735 kW/h
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 70 kg
Produção: 105 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/eci.webp', true, '2026-12-02T17:42:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-105-MG', 'Engenho para Cana 105 a Gasolina Copa Metal ECI-105-MG', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-105-MG', 'Novo', null, '43 x 64 x 81 cm', 'motor a gasolina 5,5 cv • 105 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: motor a gasolina 5,5 cv
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 71 kg
Produção: 105 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/ecimg.webp', true, '2026-12-02T17:43:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-200', 'Engenho para Cana 200 sem Motor Copa Metal ECI-200', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-200', 'Novo', null, '43 x 64 x 81 cm', 'sem motor • 200 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: sem motor
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 53 kg
Produção: 200 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/eci.webp', true, '2026-12-02T17:44:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-200-E', 'Engenho para Cana 200 com Motor Elétrico Copa Metal ECI-200', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-200', 'Novo', null, '43 x 64 x 81 cm', 'motor elétrico 1,5 cv • 200 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: motor elétrico 1,5 cv
Tensão: 127 ou 220 V
Consumo: 1,100 kW/h
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 71 kg
Produção: 200 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/eci.webp', true, '2026-12-02T17:45:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-ECI-200-MG', 'Engenho para Cana 200 a Gasolina Copa Metal ECI-200-MG', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'ECI-200-MG', 'Novo', null, '43 x 64 x 81 cm', 'motor a gasolina 5,5 cv • 200 L/h', 'Engenho para caldo de cana Copa Metal, com bica, capa e rolos em aço inox e estrutura em aço carbono.

Acionamento: motor a gasolina 5,5 cv
Dimensões (L x A x P): 430 x 640 x 810 mm
Peso: 71 kg
Produção: 200 litros/h

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/ecimg.webp', true, '2026-12-02T17:46:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-GLI-140', 'Garapeira Luxo Inox 140 Copa Metal GLI-140', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'GLI-140', 'Novo', null, '36 x 50 x 72 cm', '127 ou 220 V • motor 1 cv • 140 L/h', 'Garapeira elétrica Copa Metal para caldo de cana, com moenda, bica e capa em aço inox.

Tensão: 127 ou 220 V
Motor: 1 cv monofásico
Consumo: 0,74 kW/h
Dimensões (L x A x P): 360 x 500 x 720 mm
Peso: 53 kg
Produção: 140 litros/h
Rotação das moendas: 23 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/gli.webp', true, '2026-12-02T17:47:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-GLI-200', 'Garapeira Luxo Inox 200 Copa Metal GLI-200', 'Preparação', 'Engenhos e Garapeiras', 'Copa Metal', 'GLI-200', 'Novo', null, '36 x 50 x 72 cm', '127 ou 220 V • motor 1,5 cv • 200 L/h', 'Garapeira elétrica Copa Metal para caldo de cana, com moenda, bica e capa em aço inox.

Tensão: 127 ou 220 V
Motor: 1,5 cv monofásico
Consumo: 1,10 kW/h
Dimensões (L x A x P): 360 x 500 x 720 mm
Peso: 60 kg
Produção: 200 litros/h
Rotação das moendas: 28 rpm

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/gli.webp', true, '2026-12-02T17:48:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-45-G', 'Forno de Pizza a Gás 45 x 60 Copa Metal FP-45', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-45', 'Novo', null, '53 x 41 x 82 cm', 'Gás • 4 pizzas grandes', 'Forno de pizza a gás Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Consumo de gás: 0,84 kg/h
Queimadores: 3
Peso: 35 kg
Dimensões externas (L x A x P): 530 x 410 x 820 mm
Capacidade: 4 pizzas grandes
Lastros refratários: 1', 'Garantia de fábrica', 0, '/assets/copametal/pizzag.webp', true, '2026-12-02T17:49:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-45-E', 'Forno de Pizza Elétrico 45 x 60 Copa Metal FP-45', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-45', 'Novo', null, '53 x 41 x 82 cm', '127 ou 220 V • 3000 W • 4 pizzas grandes', 'Forno de pizza elétrico Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Tensão: 127 ou 220 V
Potência: 3000 W
Consumo: 3,0 kW/h
Resistências: 2
Dimensões externas (L x A x P): 530 x 410 x 820 mm
Capacidade: 4 pizzas grandes
Lastros refratários: 1

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzae.webp', true, '2026-12-02T17:50:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-60-G', 'Forno de Pizza a Gás 60 x 80 Copa Metal FP-60', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-60', 'Novo', null, '68 x 41 x 100 cm', 'Gás • 8 pizzas grandes', 'Forno de pizza a gás Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Consumo de gás: 1,2 kg/h
Queimadores: 3
Peso: 55 kg
Dimensões externas (L x A x P): 680 x 410 x 1000 mm
Capacidade: 8 pizzas grandes
Lastros refratários: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzag.webp', true, '2026-12-02T17:51:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-60-E', 'Forno de Pizza Elétrico 60 x 80 Copa Metal FP-60', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-60', 'Novo', null, '68 x 41 x 100 cm', '127 ou 220 V • 4000 W • 8 pizzas grandes', 'Forno de pizza elétrico Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Tensão: 127 ou 220 V
Potência: 4000 W
Consumo: 3,4 kW/h
Resistências: 2
Dimensões externas (L x A x P): 680 x 410 x 1000 mm
Capacidade: 8 pizzas grandes
Lastros refratários: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzae.webp', true, '2026-12-02T17:52:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-80-G', 'Forno de Pizza a Gás 80 x 60 Copa Metal FP-80', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-80', 'Novo', null, '88 x 41 x 78 cm', 'Gás • 8 pizzas grandes', 'Forno de pizza a gás Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Consumo de gás: 1,5 kg/h
Queimadores: 4
Peso: 55 kg
Dimensões externas (L x A x P): 880 x 410 x 780 mm
Capacidade: 8 pizzas grandes
Lastros refratários: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzag.webp', true, '2026-12-02T17:53:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-80-E', 'Forno de Pizza Elétrico 80 x 60 Copa Metal FP-80', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'FP-80', 'Novo', null, '88 x 41 x 78 cm', '127 ou 220 V • 4000 W • 8 pizzas grandes', 'Forno de pizza elétrico Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Tensão: 127 ou 220 V
Potência: 4000 W
Consumo: 4,0 kW/h
Resistências: 2
Dimensões externas (L x A x P): 880 x 410 x 780 mm
Capacidade: 8 pizzas grandes
Lastros refratários: 2

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzae.webp', true, '2026-12-02T17:54:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-PF-95-G', 'Forno de Pizza a Gás 95 x 95 Copa Metal PF-95', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'PF-95', 'Novo', null, '104 x 41 x 113 cm', 'Gás • 12 pizzas grandes', 'Forno de pizza a gás Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Consumo de gás: 2,08 kg/h
Queimadores: 4
Peso: 80 kg
Dimensões externas (L x A x P): 1040 x 410 x 1130 mm
Capacidade: 12 pizzas grandes
Lastros refratários: 4

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzag.webp', true, '2026-12-02T17:55:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-PF-95-E', 'Forno de Pizza Elétrico 95 x 95 Copa Metal PF-95', 'Cocção', 'Fornos de Pizza', 'Copa Metal', 'PF-95', 'Novo', null, '104 x 41 x 113 cm', '127 ou 220 V • 7000 W • 12 pizzas grandes', 'Forno de pizza elétrico Copa Metal, com porta de vidro temperado e lastro de pedra refratária.

Tensão: 127 ou 220 V
Potência: 7000 W
Consumo: 7,0 kW/h
Resistências: 2
Dimensões externas (L x A x P): 1040 x 410 x 1130 mm
Capacidade: 12 pizzas grandes
Lastros refratários: 4

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/pizzae.webp', true, '2026-12-02T17:56:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-2BSD', 'Fogão Industrial 2 Bocas 30 x 30 Copa Metal 2BSD', 'Cocção', 'Fogões', 'Copa Metal', '2BSD', 'Novo', null, '73,5 x 80 x 45 cm', 'Gás • 2 bocas 30 x 30', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 735 x 800 x 450 mm
Peso: 15 kg
Válvula (não inclusa): 5 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog2.webp', true, '2026-12-02T17:57:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-2BG', 'Fogão Industrial 2 Bocas 40 x 40 Copa Metal 2BG', 'Cocção', 'Fogões', 'Copa Metal', '2BG', 'Novo', null, '103,5 x 80 x 63,5 cm', 'Gás • 2 bocas 40 x 40', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 1035 x 800 x 635 mm
Peso: 25 kg
Válvula (não inclusa): 5 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog2.webp', true, '2026-12-02T17:58:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-3BSD', 'Fogão Industrial 3 Bocas 30 x 30 Copa Metal 3BSD', 'Cocção', 'Fogões', 'Copa Metal', '3BSD', 'Novo', null, '109,5 x 80 x 45 cm', 'Gás • 3 bocas 30 x 30', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 1095 x 800 x 450 mm
Peso: 21 kg
Válvula (não inclusa): 5 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog3.webp', true, '2026-12-02T17:59:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-3BG', 'Fogão Industrial 3 Bocas 40 x 40 Copa Metal 3BG', 'Cocção', 'Fogões', 'Copa Metal', '3BG', 'Novo', null, '150,5 x 80 x 63,5 cm', 'Gás • 3 bocas 40 x 40', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 1505 x 800 x 635 mm
Peso: 35 kg
Válvula (não inclusa): 5 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog3.webp', true, '2026-12-02T18:00:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-4BSD', 'Fogão Industrial 4 Bocas 30 x 30 Copa Metal 4BSD', 'Cocção', 'Fogões', 'Copa Metal', '4BSD', 'Novo', null, '74 x 80 x 80 cm', 'Gás • 4 bocas 30 x 30', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 740 x 800 x 800 mm
Peso: 25 kg
Válvula (não inclusa): 7 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog4.webp', true, '2026-12-02T18:01:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-4BG', 'Fogão Industrial 4 Bocas 40 x 40 Copa Metal 4BG', 'Cocção', 'Fogões', 'Copa Metal', '4BG', 'Novo', null, '103,5 x 80 x 113 cm', 'Gás • 4 bocas 40 x 40', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 1035 x 800 x 1130 mm
Peso: 40 kg
Válvula (não inclusa): 7 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog4.webp', true, '2026-12-02T18:02:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-6BSD', 'Fogão Industrial 6 Bocas 30 x 30 Copa Metal 6BSD', 'Cocção', 'Fogões', 'Copa Metal', '6BSD', 'Novo', null, '81,5 x 80 x 109,5 cm', 'Gás • 6 bocas 30 x 30', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 815 x 800 x 1095 mm
Peso: 40 kg
Válvula (não inclusa): 7 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog6.webp', true, '2026-12-02T18:03:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-6BG', 'Fogão Industrial 6 Bocas 40 x 40 Copa Metal 6BG', 'Cocção', 'Fogões', 'Copa Metal', '6BG', 'Novo', null, '150,5 x 80 x 111 cm', 'Gás • 6 bocas 40 x 40', 'Fogão industrial Copa Metal, com estrutura em aço inox ou carbono e grelhas em aço laminado ou ferro fundido. Acima de 6 bocas o fogão é modular.

Dimensões (L x A x P): 1505 x 800 x 1110 mm
Peso: 60 kg
Válvula (não inclusa): 7 kg
Acessórios opcionais: chapa, banho-maria, forno, queimador central, alta ou baixa pressão

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/fog6.webp', true, '2026-12-02T18:04:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-AV-FP', 'Forno Avulso Pequeno para Fogão 50 L Copa Metal FP', 'Cocção', 'Fornos', 'Copa Metal', 'FP', 'Novo', null, '60 x 45 x 40 cm', '50 L • com cavalete', 'Forno Avulso Pequeno para Fogão Copa Metal, com porta em inox ou vidro, acompanha cavalete.

Dimensões externas: 600 x 450 x 400 mm
Dimensões internas: 490 x 350 x 300 mm
Peso: 11 kg
Volume: 50 L

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/favulso.webp', true, '2026-12-02T18:05:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-AV-FG', 'Forno Avulso Grande para Fogão 90 L Copa Metal FG', 'Cocção', 'Fornos', 'Copa Metal', 'FG', 'Novo', null, '60 x 45 x 60 cm', '90 L • com cavalete', 'Forno Avulso Grande para Fogão Copa Metal, com porta em inox ou vidro, acompanha cavalete.

Dimensões externas: 600 x 450 x 600 mm
Dimensões internas: 490 x 350 x 550 mm
Peso: 14 kg
Volume: 90 L

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/favulso.webp', true, '2026-12-02T18:06:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-35', 'Fritador Pasteleiro a Gás 35 cm Copa Metal FP-35', 'Cocção', 'Fritadeiras e Tachos', 'Copa Metal', 'FP-35', 'Novo', null, '35 x 87 x 48 cm', 'Gás • 1 queimador • 6 L', 'Fritador Pasteleiro a Gás 35 cm Copa Metal, com tacho esmaltado antiaderente e estrutura em aço carbono.

Dimensões (L x A x P): 350 x 870 x 480 mm
Peso: 8 kg
Volume: 6 L', 'Garantia de fábrica', 0, '/assets/copametal/tacho-gas.webp', true, '2026-12-02T18:07:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FP-55', 'Fritador Pasteleiro a Gás 55 cm Copa Metal FP-55', 'Cocção', 'Fritadeiras e Tachos', 'Copa Metal', 'FP-55', 'Novo', null, '55 x 95 x 66 cm', 'Gás • 1 queimador • 19 L', 'Fritador Pasteleiro a Gás 55 cm Copa Metal, com tacho esmaltado antiaderente e estrutura em aço carbono.

Dimensões (L x A x P): 550 x 950 x 660 mm
Peso: 10 kg
Volume: 19 L

Foto ilustrativa da linha.', 'Garantia de fábrica', 0, '/assets/copametal/tacho-gas.webp', true, '2026-12-02T18:08:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FPE-35', 'Fritador Pasteleiro Elétrico 35 cm Copa Metal FPE-35', 'Cocção', 'Fritadeiras e Tachos', 'Copa Metal', 'FPE-35', 'Novo', null, '46 x 85 x 38 cm', '127/220 V • 2,5/3,0 kW • 6 L', 'Fritador Pasteleiro Elétrico 35 cm Copa Metal, com tacho esmaltado antiaderente e estrutura em aço carbono.

Dimensões (L x A x P): 460 x 850 x 380 mm
Peso: 9 kg
Volume: 6 L', 'Garantia de fábrica', 0, '/assets/copametal/tacho-ele.webp', true, '2026-12-02T18:09:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-1A-127', 'Forno Elétrico 1 Assadeira 127 V Copa Metal FTE-1A', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-1A', 'Novo', null, '46,5 x 45 x 55 cm', '127 V • 0,65 kW • 48 L', 'Forno elétrico de bancada Copa Metal em aço inox com porta de vidro temperado.

Tensão: 127 V
Potência: 0,65 kW
Dimensões (L x A x P): 465 x 450 x 550 mm
Peso: 30 kg
Volume: 48 L
Temperatura máxima: 250 °C
Assadeira: 1 de 355 x 400 mm', 'Garantia de fábrica', 0, '/assets/copametal/fte1a.webp', true, '2026-12-02T18:10:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-1A-220', 'Forno Elétrico 1 Assadeira 220 V Copa Metal FTE-1A', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-1A', 'Novo', null, '46,5 x 45 x 55 cm', '220 V • 1,0 kW • 48 L', 'Forno elétrico de bancada Copa Metal em aço inox com porta de vidro temperado.

Tensão: 220 V
Potência: 1,0 kW
Dimensões (L x A x P): 465 x 450 x 550 mm
Peso: 30 kg
Volume: 48 L
Temperatura máxima: 250 °C
Assadeira: 1 de 355 x 400 mm', 'Garantia de fábrica', 0, '/assets/copametal/fte1a.webp', true, '2026-12-02T18:11:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTE-4A', 'Forno Turbo Elétrico 4 Assadeiras Copa Metal FTE-4A', 'Cocção', 'Fornos', 'Copa Metal', 'FTE-4A', 'Novo', null, '65 x 51 x 49 cm', '220 V • 3 kW • 70 L', 'Forno Turbo Elétrico 4 Assadeiras Copa Metal em aço inox com porta de vidro temperado.

Tensão: 220 V
Potência: 3,0 kW
Dimensões (L x A x P): 650 x 510 x 490 mm
Peso: 33 kg
Volume: 70 L
Temperatura máxima: 250 °C
Assadeiras: 4 de 350 x 350 mm', 'Garantia de fábrica', 0, '/assets/copametal/fte4a.webp', true, '2026-12-02T18:12:00.000Z') on conflict (sku) do nothing;
insert into public.equipments (sku, name, category, subcategory, brand, model, condition, tag, dimensions, spec, description, warranty, stock, image_url, active, created_at) values ('CM-FTEV-4A', 'Forno Turbo Elétrico com Vapor 4 Assadeiras Copa Metal FTEV-4A', 'Cocção', 'Fornos', 'Copa Metal', 'FTEV-4A', 'Novo', null, '65 x 51 x 49 cm', '220 V • 3 kW • 70 L', 'Forno Turbo Elétrico com Vapor 4 Assadeiras Copa Metal em aço inox com porta de vidro temperado.

Tensão: 220 V
Potência: 3,0 kW
Dimensões (L x A x P): 650 x 510 x 490 mm
Peso: 33 kg
Volume: 70 L
Temperatura máxima: 230 °C
Assadeiras: 4 de 350 x 350 mm', 'Garantia de fábrica', 0, '/assets/copametal/ftev4a.webp', true, '2026-12-02T18:13:00.000Z') on conflict (sku) do nothing;
update public.equipments set subcategory = 'Fornos' where sku = 'CLM-FC10' and subcategory = '';
update public.equipments set subcategory = 'Fatiadores de Frios' where sku = 'CLM-FF300' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'CLM-BP20' and subcategory = '';
update public.equipments set subcategory = 'Geladeiras e Pass-Through' where sku = 'CLM-GC04' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'CLM-FI02' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'CLM-MI190' and subcategory = '';
update public.equipments set subcategory = 'Geladeiras e Pass-Through' where sku = 'CLM-GRCS3P' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'BATI-10B110' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'BATI-20B110' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'BATI-30B110' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'BATI-40XB110' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'BATI-60B220' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'AMASA-10B110' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'AMASA-20B110' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'AMASA-40B220' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'AMASA-50B220' and subcategory = '';
update public.equipments set subcategory = 'Moedores, Serras e Mixers' where sku = 'MOCA-12B110' and subcategory = '';
update public.equipments set subcategory = 'Moedores, Serras e Mixers' where sku = 'SICA-222B110' and subcategory = '';
update public.equipments set subcategory = 'Moedores, Serras e Mixers' where sku = 'SICA-295RB110' and subcategory = '';
update public.equipments set subcategory = 'Moedores, Serras e Mixers' where sku = 'TURLIC-280B110' and subcategory = '';
update public.equipments set subcategory = 'Seladoras a Vácuo' where sku = 'EVAC-20B110' and subcategory = '';
update public.equipments set subcategory = 'Seladoras a Vácuo' where sku = 'EVAC-40B220' and subcategory = '';
update public.equipments set subcategory = 'Sacos para Vácuo' where sku = 'BOVAC-20A' and subcategory = '';
update public.equipments set subcategory = 'Sacos para Vácuo' where sku = 'BOVAC-23A' and subcategory = '';
update public.equipments set subcategory = 'Sacos para Vácuo' where sku = 'BOVAC-25A' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RR-VR1250' and subcategory = '';
update public.equipments set subcategory = 'Balcões Caixa' where sku = 'RR-BC600' and subcategory = '';
update public.equipments set subcategory = 'Balcões Caixa' where sku = 'RR-BC800' and subcategory = '';
update public.equipments set subcategory = 'Balcões Caixa' where sku = 'RR-BC1000' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'RR-VS1000' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'RR-VS1250' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'RR-VS1500' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'RR-VS1800' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'RR-VS2000' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BP1000' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BP1250' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BP1500' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BP1800' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BP2000' and subcategory = '';
update public.equipments set subcategory = 'Geladeiras e Pass-Through' where sku = 'RR-G06P' and subcategory = '';
update public.equipments set subcategory = 'Geladeiras e Pass-Through' where sku = 'RR-G04P' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BEC1500' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BEC1800' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BEC2000' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BE1500' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BE1800' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RR-BE2000' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127VPPI' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V2BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V3BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V4BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCD127V6BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCD127V8BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCD127V10BPP' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V3B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V4B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V5B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V6B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V7B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V8B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSV127V10B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V6B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V8B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V10B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V12B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V14B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V16B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVSVD127V20B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V2B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V3B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V4B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V5B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCS127V6B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCDS127V4B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCDS127V6B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCDS127V8B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCDS127V10B' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EEVCDS127V12B' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'SUP-FRIT2C' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'SUP-FRIT1C' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'SUP-FRIT357' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'SUP-CHURR' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'SUP-SECPAST' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'SUP-RECHAUD' and subcategory = '';
update public.equipments set subcategory = 'Copeiras' where sku = 'SUP-COPEIRA' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'SUP-MESAFR' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'SUP-MARM' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-THUNDER-CT' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-THUNDER-ST' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-THUNDER-II' and subcategory = '';
update public.equipments set subcategory = 'Tabelas Digitais' where sku = 'UPX-TABELA-DIG' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-EA15' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-EA20' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-EA32' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-ACQUA' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-WINDD3' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-WINDD3P' and subcategory = '';
update public.equipments set subcategory = 'Comerciais' where sku = 'UPX-WINDD3C' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEUL-PAD' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEONE-PAD' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEUL' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEONE' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEONE-PREM' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEONE-600' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEUL-MOVEL' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-BLUEONE-PMOVEL' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-SLIM-X1' and subcategory = '';
update public.equipments set subcategory = 'Industriais e de Plataforma' where sku = 'UPX-SLIM-X4' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-REST-EA20' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-REST-EA32' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-REST-WD3' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-EA32-SIMP' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-WD3-SIMP' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-WIND-SUPER' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-WIND-MEGA' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-WD3R-WIFI' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-MEGA-RIBBON' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-BLUEONE' and subcategory = '';
update public.equipments set subcategory = 'Combos' where sku = 'UPX-CMB-SLIM' and subcategory = '';
update public.equipments set subcategory = 'Checkout e Indicadores' where sku = 'UPX-CHECKOUT-R7' and subcategory = '';
update public.equipments set subcategory = 'Checkout e Indicadores' where sku = 'UPX-SELF-CHECKOUT' and subcategory = '';
update public.equipments set subcategory = 'Checkout e Indicadores' where sku = 'UPX-IDX-10000' and subcategory = '';
update public.equipments set subcategory = 'Impressoras e Leitores' where sku = 'UPX-UBR01' and subcategory = '';
update public.equipments set subcategory = 'Impressoras e Leitores' where sku = 'UPX-SPRINTER-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Impressoras e Leitores' where sku = 'UPX-PRINTER-R' and subcategory = '';
update public.equipments set subcategory = 'Impressoras e Leitores' where sku = 'UPX-TERMO-RIBBON' and subcategory = '';
update public.equipments set subcategory = 'Fatiadores de Frios' where sku = 'UPX-LASER-300' and subcategory = '';
update public.equipments set subcategory = 'Fatiadores de Frios' where sku = 'UPX-LASER-300B' and subcategory = '';
update public.equipments set subcategory = 'Fatiadores de Frios' where sku = 'UPX-BRUTUS' and subcategory = '';
update public.equipments set subcategory = 'Médicas e Antropométricas' where sku = 'UPX-BLUEUL-PERS' and subcategory = '';
update public.equipments set subcategory = 'Médicas e Antropométricas' where sku = 'UPX-BLUEUL-PREM' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-002' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-003' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-004' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-005' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-006' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-007' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-008' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-014-PC' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-015' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-016' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-018' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-012' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-013' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-017' and subcategory = '';
update public.equipments set subcategory = 'Cervejeiras' where sku = 'RF-019' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-003-F' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-005-F' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-011-PV' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-003-ES' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-009' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-011' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-101' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-102' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-103' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-104' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-105' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-106' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-107' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-108' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-311' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-312' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-031' and subcategory = '';
update public.equipments set subcategory = 'Conservadores e Ilhas' where sku = 'RF-033' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-005-C' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-006-C' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-007-C' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-008-C' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-020-V' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-022-V' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-023-V' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-024-V' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-020' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-022' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-023' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-024' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-020-B' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-022-B' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-023-B' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-024-B' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-053-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-055-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-057-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-059-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-053-PLUS-PV' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-055-PLUS-PV' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-057-PLUS-PV' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-059-PLUS-PV' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-034-C' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-038-C' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-042-C' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-046-C' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-034' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-038' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-042' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-046' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-037' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-041' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-045' and subcategory = '';
update public.equipments set subcategory = 'Balcões' where sku = 'RF-049' and subcategory = '';
update public.equipments set subcategory = 'Geladeiras e Pass-Through' where sku = 'RF-051' and subcategory = '';
update public.equipments set subcategory = 'Estufas e Pass-Through' where sku = 'EF-003' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-062' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-064' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-067' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-065' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-068' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-064-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-067-PLUS' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-064-E' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-067-E' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-062-T' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-066' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-052' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-054' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-056' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-058' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-060' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-052-PR' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-054-PR' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-056-PR' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-058-PR' and subcategory = '';
update public.equipments set subcategory = 'Minicâmaras' where sku = 'RF-060-PR' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'RF-114-B' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'RF-118' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'RF-116-B' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'RF-120' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-301-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-302-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-303-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-304-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-201-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-202-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-203-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-204-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-101-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-102-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-103-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-104-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-105-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-106-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-107-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-108-S' and subcategory = '';
update public.equipments set subcategory = 'Expositores e Visa Coolers' where sku = 'RF-001-S' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-321-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-322-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-325-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-326-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-351-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-352-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Refrigeradas' where sku = 'RF-354-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-221-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines Aquecidas' where sku = 'EF-222-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-121-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-123-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-124-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-125-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-126-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-005-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-006-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-007-V' and subcategory = '';
update public.equipments set subcategory = 'Vitrines e Estantes' where sku = 'VF-008-V' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-361' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-362' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-365' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-366' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-072-C' and subcategory = '';
update public.equipments set subcategory = 'Açougue' where sku = 'RF-074-C' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-005' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-006' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-007' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-008' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-132' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-133' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-134' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-135' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-011' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-012' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-001' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-002' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-003' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-004' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-126' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-127' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-128' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-129' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-009' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-010' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-001-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-002-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-003-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'BF-004-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-126-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-127-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-128-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets Frios' where sku = 'RF-129-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-009-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'VF-010-V' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'RF-130' and subcategory = '';
update public.equipments set subcategory = 'Buffets' where sku = 'RF-131' and subcategory = '';
update public.equipments set subcategory = 'Processadores' where sku = 'CM-MPA-30' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPM-390' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPT-390' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPM-500' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPT-500' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPTS-600' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CPTSI-600' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CMP-300' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-CMI-200' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-MS-300' and subcategory = '';
update public.equipments set subcategory = 'Cilindros e Modeladoras' where sku = 'CM-MS-400' and subcategory = '';
update public.equipments set subcategory = 'Batedeiras' where sku = 'CM-BBI-12' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-MRM-25-220V' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-MRT-25-220V' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-MRT-25-380V' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-MRT-25-380-3' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-ASR-07' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-ASR-15' and subcategory = '';
update public.equipments set subcategory = 'Masseiras e Misturadoras' where sku = 'CM-ASR-25' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTG-5' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-5' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTG-8' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-8' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTG-10' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-10' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTG-12' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-12' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'CM-ARMA-20' and subcategory = '';
update public.equipments set subcategory = 'Fermentação e Armários' where sku = 'CM-ESQU-020' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'CM-MTI-070' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'CM-MTI-120' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'CM-MTI-150' and subcategory = '';
update public.equipments set subcategory = 'Mesas e Bancadas' where sku = 'CM-MTI-180' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-SD-60' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-SDP-70' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-SDP-90' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-SD-100' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-SD-120' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-500-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-700-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-700-50-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-900-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CHP-900-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-900-50-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-1100-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CHP-1100-40-5' and subcategory = '';
update public.equipments set subcategory = 'Chapas, Sanduicheiras e Churrasqueiras' where sku = 'CM-CH-1100-50-5' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-70' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-105' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-105-E' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-105-MG' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-200' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-200-E' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-ECI-200-MG' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-GLI-140' and subcategory = '';
update public.equipments set subcategory = 'Engenhos e Garapeiras' where sku = 'CM-GLI-200' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-45-G' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-45-E' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-60-G' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-60-E' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-80-G' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-FP-80-E' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-PF-95-G' and subcategory = '';
update public.equipments set subcategory = 'Fornos de Pizza' where sku = 'CM-PF-95-E' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-2BSD' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-2BG' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-3BSD' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-3BG' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-4BSD' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-4BG' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-6BSD' and subcategory = '';
update public.equipments set subcategory = 'Fogões' where sku = 'CM-6BG' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-AV-FP' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-AV-FG' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'CM-FP-35' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'CM-FP-55' and subcategory = '';
update public.equipments set subcategory = 'Fritadeiras e Tachos' where sku = 'CM-FPE-35' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-1A-127' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-1A-220' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTE-4A' and subcategory = '';
update public.equipments set subcategory = 'Fornos' where sku = 'CM-FTEV-4A' and subcategory = '';

commit;

select count(*) as equipamentos_cadastrados from public.equipments;
