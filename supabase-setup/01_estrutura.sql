-- Rodar UMA vez, em um projeto Supabase novo e vazio.
begin;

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

commit;
