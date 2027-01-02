import { createFileRoute, Link } from "@tanstack/react-router";
import { useSuspenseQuery } from "@tanstack/react-query";
import { useMemo, useState } from "react";
import {
  ArrowDown,
  Handshake,
  MessageCircle,
  Package,
  Search,
  SearchX,
  Truck,
  BadgeCheck,
} from "lucide-react";
import { StoreFooter, StoreHeader } from "@/components/claumaq/StoreHeader";
import { QuoteDialog } from "@/components/claumaq/QuoteDialog";
import { publicEquipmentsQuery, type Equipment } from "@/lib/equipments";
import { companyWhatsappLink } from "@/lib/claumaq";
import { categoriesQuery } from "@/lib/categories";
import { activeBannersQuery } from "@/lib/banners";
import { OTHER_SUBCATEGORY, subcategoriesFor, subcategoryOf } from "@/lib/subcategories";
import { BannerCarousel } from "@/components/claumaq/BannerCarousel";

type Search = { q?: string; cat?: string; sub?: string; cond?: string; brand?: string };

export const Route = createFileRoute("/")({
  validateSearch: (s: Record<string, unknown>): Search => {
    const out: Search = {};
    for (const k of ["q", "cat", "sub", "cond", "brand"] as const) {
      const v = s[k];
      if (typeof v === "string" && v) out[k] = v;
    }
    return out;
  },
  head: () => ({
    meta: [
      { title: "CLAUMAQ Equipamentos — Loja Virtual de Gastronomia" },
      {
        name: "description",
        content:
          "Fornos, refrigeradores, batedeiras e mobiliário inox novos e usados revisados. Proposta direta pelo WhatsApp, 50% no pedido + 50% na entrega.",
      },
      { property: "og:title", content: "CLAUMAQ Equipamentos — Loja Virtual" },
      {
        property: "og:description",
        content: "Equipamentos para cozinhas profissionais com proposta pelo WhatsApp.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  loader: async ({ context }) => {
    await Promise.all([
      context.queryClient.ensureQueryData(publicEquipmentsQuery()),
      context.queryClient.ensureQueryData(categoriesQuery()),
      context.queryClient.ensureQueryData(activeBannersQuery()),
    ]);
  },
  component: Catalog,
});

function Catalog() {
  const { data } = useSuspenseQuery(publicEquipmentsQuery());
  const { data: categories = [] } = useSuspenseQuery(categoriesQuery());
  const { data: banners } = useSuspenseQuery(activeBannersQuery());
  const search = Route.useSearch();
  const navigate = Route.useNavigate();
  const [selected, setSelected] = useState<Equipment | null>(null);
  const brands = useMemo(() => [...new Set(data.map((e) => e.brand))].sort(), [data]);

  const set = (patch: { [K in keyof Search]?: string | undefined }) =>
    navigate({
      to: ".",
      search: (prev) => {
        const next: Record<string, string | undefined> = { ...prev, ...patch };
        const out: Search = {};
        for (const k of ["q", "cat", "sub", "cond", "brand"] as const) {
          const v = next[k];
          if (v) out[k] = v;
        }
        return out;
      },
      replace: true,
      resetScroll: false,
    });

  const list = data.filter((e) => {
    const q = search.q?.toLowerCase();
    if (q && !`${e.name} ${e.brand} ${e.model} ${e.sku}`.toLowerCase().includes(q)) return false;
    if (search.cat && e.category !== search.cat) return false;
    if (search.sub && subcategoryOf(e) !== search.sub) return false;
    if (search.cond && e.condition !== search.cond) return false;
    if (search.brand && e.brand !== search.brand) return false;
    return true;
  });
  const featured = data.filter((e) => e.tag);
  const subcategories = useMemo(() => {
    if (!search.cat) return [];
    const counts = new Map<string, number>();
    for (const e of data) {
      if (e.category !== search.cat) continue;
      const name = subcategoryOf(e);
      counts.set(name, (counts.get(name) ?? 0) + 1);
    }
    const order = [...subcategoriesFor(search.cat), OTHER_SUBCATEGORY];
    const rank = (name: string) => (order.includes(name) ? order.indexOf(name) : order.length);
    return [...counts].sort(([a], [b]) => rank(a) - rank(b) || a.localeCompare(b));
  }, [data, search.cat]);

  return (
    <div className="min-h-screen bg-background">
      <StoreHeader>
        <label className="relative block">
          <Search className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
          <input
            value={search.q ?? ""}
            onChange={(e) => set({ q: e.target.value || undefined })}
            placeholder="Pesquisar equipamentos"
            aria-label="Pesquisar equipamentos"
            className="h-11 w-full rounded-md border border-input bg-background pl-10 pr-3 text-sm outline-hidden focus:ring-2 focus:ring-ring"
          />
        </label>
      </StoreHeader>

      <nav className="border-b border-border bg-card">
        <div className="mx-auto flex max-w-7xl gap-1 overflow-x-auto px-4 md:px-6">
          {[undefined, ...categories.map((c) => c.name)].map((c) => (
            <button
              key={c ?? "all"}
              onClick={() => set({ cat: c, sub: undefined })}
              className={`shrink-0 border-b-2 px-4 py-3 text-sm font-bold transition-colors ${search.cat === c ? "border-gold text-primary" : "border-transparent text-muted-foreground hover:text-primary"}`}
            >
              {c ?? "Todos os Equipamentos"}
            </button>
          ))}
        </div>
      </nav>

      {subcategories.length > 0 && (
        <nav aria-label="Subcategorias" className="border-b border-border bg-muted/40">
          <div className="mx-auto flex max-w-7xl flex-wrap gap-2 px-4 py-3 md:px-6">
            {[undefined, ...subcategories.map(([name]) => name)].map((name) => (
              <button
                key={name ?? "all"}
                onClick={() => set({ sub: name })}
                aria-pressed={search.sub === name}
                className={`rounded-full border px-3 py-1.5 text-xs font-bold transition-colors ${search.sub === name ? "border-primary bg-primary text-primary-foreground" : "border-border bg-card text-muted-foreground hover:text-primary"}`}
              >
                {name ?? "Todas"}
                {name && ` (${subcategories.find(([n]) => n === name)?.[1]})`}
              </button>
            ))}
          </div>
        </nav>
      )}

      <BannerCarousel banners={banners} />

      <section className="relative overflow-hidden bg-primary text-primary-foreground">
        <div className="absolute inset-y-0 right-0 hidden w-1/2 md:block">
          {data[0]?.image_url && (
            <img
              src={data[0].image_url}
              alt=""
              className="h-full w-full object-cover opacity-30"
              fetchPriority="high"
            />
          )}
          <div className="absolute inset-0 bg-linear-to-r from-primary to-transparent" />
        </div>
        <div className="relative mx-auto max-w-7xl px-4 py-14 md:px-6 md:py-20">
          <span className="inline-flex items-center gap-1.5 rounded-full bg-gold/20 px-3 py-1 text-xs font-bold text-gold">
            <BadgeCheck className="size-3.5" /> Linha Gastronômica Profissional
          </span>
          <h1 className="mt-4 max-w-2xl text-3xl font-bold leading-tight md:text-5xl">
            Equipamentos para sua cozinha com proposta sob medida pelo WhatsApp
          </h1>
          <p className="mt-4 max-w-xl text-base opacity-85">
            Máquinas novas e usadas revisadas para restaurantes, padarias e açougues. Condição
            facilitada em 50% na confirmação + 50% na entrega e frete negociado à parte.
          </p>
          <div className="mt-8 flex flex-wrap gap-3">
            <a
              href="#catalogo"
              className="inline-flex items-center gap-2 rounded-md bg-gold px-5 py-3 text-sm font-bold text-primary hover:opacity-90"
            >
              Explorar catálogo <ArrowDown className="size-4" />
            </a>
            <a
              href={companyWhatsappLink("Olá! Gostaria de solicitar uma proposta.")}
              target="_blank"
              rel="noreferrer"
              className="inline-flex items-center gap-2 rounded-md bg-whatsapp px-5 py-3 text-sm font-bold text-whatsapp-foreground hover:opacity-90"
            >
              <MessageCircle className="size-4" /> Solicitar proposta pelo WhatsApp
            </a>
          </div>
        </div>
      </section>

      <main
        id="catalogo"
        className="mx-auto grid max-w-7xl gap-8 px-4 py-10 md:px-6 lg:grid-cols-[260px_minmax(0,1fr)]"
      >
        <aside className="space-y-6">
          <div className="rounded-lg border border-border bg-card p-5">
            <div className="mb-4 flex items-center justify-between">
              <p className="font-bold text-primary">Filtrar Equipamentos</p>
              <button
                onClick={() => navigate({ to: ".", search: {} })}
                className="text-xs font-bold text-gold-deep hover:underline"
              >
                Limpar
              </button>
            </div>
            <FilterSelect
              label="Categoria"
              value={search.cat}
              onChange={(v) => set({ cat: v, sub: undefined })}
              options={categories.map((c) => c.name)}
              all="Todas as categorias"
            />
            <FilterSelect
              label="Condição"
              value={search.cond}
              onChange={(v) => set({ cond: v })}
              options={["Novo", "Usado Revisado"]}
              all="Todos (Novos e Usados)"
            />
            <FilterSelect
              label="Marca"
              value={search.brand}
              onChange={(v) => set({ brand: v })}
              options={brands}
              all="Todas as marcas"
            />
          </div>
          <div className="rounded-lg border border-gold/40 bg-gold-container p-5 text-sm">
            <p className="flex items-center gap-2 font-bold text-primary">
              <Handshake className="size-4" /> Como funciona a compra
            </p>
            <p className="mt-2 text-foreground/80">
              Solicite a proposta sem cadastro. Pagamento em{" "}
              <b>50% na confirmação + 50% na entrega</b>, com frete negociado separadamente.
            </p>
          </div>
        </aside>

        <div>
          {!search.q && !search.cat && featured.length > 0 && (
            <p className="mb-1 text-xs font-bold uppercase tracking-widest text-gold-deep">
              Destaques, Lançamentos e Ofertas
            </p>
          )}
          <div className="mb-6 flex flex-wrap items-end justify-between gap-2">
            <h2 className="text-2xl font-bold text-primary">Catálogo de Equipamentos</h2>
            <p className="flex items-center gap-1.5 text-sm text-muted-foreground">
              <Truck className="size-4" /> Exibindo {list.length} equipamento
              {list.length === 1 ? "" : "s"} • Envio para todo Brasil
            </p>
          </div>
          {list.length === 0 ? (
            <div className="rounded-lg border border-dashed border-border bg-card py-16 text-center">
              <SearchX className="mx-auto size-10 text-muted-foreground" />
              <p className="mt-3 font-bold text-primary">Nenhum equipamento encontrado</p>
              <p className="text-sm text-muted-foreground">
                Tente limpar os filtros ou buscar por outro modelo.
              </p>
              <button
                onClick={() => navigate({ to: ".", search: {} })}
                className="mt-4 text-sm font-bold text-gold-deep hover:underline"
              >
                Mostrar todo o catálogo
              </button>
            </div>
          ) : (
            <div className="grid gap-5 sm:grid-cols-2 xl:grid-cols-3">
              {list.map((e) => (
                <EquipmentCard key={e.id} e={e} onQuote={() => setSelected(e)} />
              ))}
            </div>
          )}
        </div>
      </main>
      <StoreFooter />
      <QuoteDialog
        equipment={selected}
        open={!!selected}
        onOpenChange={(o) => !o && setSelected(null)}
      />
    </div>
  );
}

function FilterSelect({
  label,
  value,
  onChange,
  options,
  all,
}: {
  label: string;
  value: string | undefined;
  onChange: (v: string | undefined) => void;
  options: readonly string[];
  all: string;
}) {
  return (
    <label className="mb-4 block text-sm">
      <span className="mb-1.5 block font-bold text-muted-foreground">{label}</span>
      <select
        value={value ?? ""}
        onChange={(e) => onChange(e.target.value || undefined)}
        className="h-10 w-full rounded-md border border-input bg-background px-3"
      >
        <option value="">{all}</option>
        {options.map((o) => (
          <option key={o} value={o}>
            {o}
          </option>
        ))}
      </select>
    </label>
  );
}

function tagClass(tag: string) {
  if (tag === "Oferta") return "bg-gold text-primary";
  if (tag === "Lançamento") return "bg-success text-primary-foreground";
  return "bg-primary text-primary-foreground";
}

function EquipmentCard({ e, onQuote }: { e: Equipment; onQuote: () => void }) {
  return (
    <article className="flex flex-col overflow-hidden rounded-lg border border-border bg-card shadow-card transition-transform hover:-translate-y-0.5">
      <Link
        to="/equipamento/$sku"
        params={{ sku: e.sku }}
        className="relative block aspect-[4/3] bg-white"
      >
        {e.image_url ? (
          <img
            src={e.image_url}
            alt={e.name}
            loading="lazy"
            className="h-full w-full object-contain p-2"
          />
        ) : (
          <div className="flex h-full w-full flex-col items-center justify-center gap-2 px-4 text-center text-muted-foreground">
            <Package className="size-10 text-primary/40" />
            <span className="font-mono text-xs font-bold text-primary/70">
              {e.brand ? `${e.brand} • ` : ""}
              {e.sku}
            </span>
          </div>
        )}
        {e.tag && (
          <span
            className={`absolute left-3 top-3 rounded px-2 py-0.5 text-xs font-bold ${tagClass(e.tag)}`}
          >
            {e.tag}
          </span>
        )}
        <span className="absolute right-3 top-3 rounded bg-card/90 px-2 py-0.5 text-xs font-bold text-primary">
          {e.condition}
        </span>
      </Link>
      <div className="flex flex-1 flex-col p-4">
        <p className="font-mono text-xs text-muted-foreground">
          SKU {e.sku} •{" "}
          <span className="font-sans font-bold text-primary/80">
            {e.category} › {subcategoryOf(e)}
          </span>
        </p>
        <Link
          to="/equipamento/$sku"
          params={{ sku: e.sku }}
          className="mt-1 font-serif text-lg font-bold leading-snug text-primary hover:underline"
        >
          {e.name}
        </Link>
        <p className="mt-1 text-sm text-muted-foreground">
          {e.brand} • {e.model}
        </p>
        <dl className="mt-3 space-y-1 text-xs text-foreground/80">
          <div className="flex justify-between gap-2">
            <dt>Dimensões</dt>
            <dd className="font-mono">{e.dimensions}</dd>
          </div>
          <div className="flex justify-between gap-2">
            <dt>Especificação</dt>
            <dd className="text-right">{e.spec}</dd>
          </div>
        </dl>
        <button
          onClick={onQuote}
          className="mt-4 inline-flex h-10 items-center justify-center gap-2 rounded-md bg-whatsapp text-sm font-bold text-whatsapp-foreground hover:opacity-90"
        >
          <MessageCircle className="size-4" /> Solicitar Proposta
        </button>
      </div>
    </article>
  );
}
