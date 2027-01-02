import { subcategoryOf } from "@/lib/subcategories";
import { createFileRoute, Link, notFound, type ErrorComponentProps } from "@tanstack/react-router";
import { useSuspenseQuery } from "@tanstack/react-query";
import { useState } from "react";
import { CheckCircle2, CreditCard, MessageCircle, Package, Truck } from "lucide-react";
import { StoreFooter, StoreHeader } from "@/components/claumaq/StoreHeader";
import { QuoteDialog } from "@/components/claumaq/QuoteDialog";
import { equipmentBySkuQuery } from "@/lib/equipments";

export const Route = createFileRoute("/equipamento/$sku")({
  loader: async ({ context, params }) => {
    const e = await context.queryClient.ensureQueryData(equipmentBySkuQuery(params.sku));
    if (!e) throw notFound();
    return { name: e.name, description: e.description };
  },
  head: ({ loaderData }) => ({
    meta: loaderData
      ? [
          { title: `${loaderData.name} — CLAUMAQ Equipamentos` },
          { name: "description", content: loaderData.description.slice(0, 155) },
          { property: "og:title", content: loaderData.name },
          { property: "og:description", content: loaderData.description.slice(0, 155) },
          { property: "og:type", content: "product" },
          { name: "twitter:card", content: "summary_large_image" },
        ]
      : [{ title: "Equipamento — CLAUMAQ" }, { name: "robots", content: "noindex" }],
  }),
  component: EquipmentPage,
  notFoundComponent: () => (
    <div className="p-16 text-center">
      <p className="font-serif text-2xl text-primary">Equipamento não encontrado</p>
      <Link to="/" className="mt-4 inline-block font-bold text-gold-deep">
        ← Voltar para o catálogo
      </Link>
    </div>
  ),
  errorComponent: ({ error }: ErrorComponentProps) => (
    <div className="p-16 text-center">
      {error instanceof Error ? error.message : "Erro ao carregar"}
    </div>
  ),
});

function EquipmentPage() {
  const { sku } = Route.useParams();
  const { data: e } = useSuspenseQuery(equipmentBySkuQuery(sku));
  const [open, setOpen] = useState(false);
  if (!e) return null;
  return (
    <div className="min-h-screen bg-background">
      <StoreHeader />
      <main className="mx-auto max-w-7xl px-4 py-8 md:px-6">
        <nav className="mb-6 text-sm text-muted-foreground">
          <Link to="/" className="hover:text-primary">
            Loja Virtual
          </Link>{" "}
          /{" "}
          <Link to="/" search={{ cat: e.category }} className="hover:text-primary">
            {e.category}
          </Link>{" "}
          / <span className="text-foreground">{e.name}</span>
        </nav>
        <div className="grid gap-8 lg:grid-cols-12">
          <div className="lg:col-span-7">
            <div className="aspect-[4/3] overflow-hidden rounded-lg border border-border bg-white">
              {e.image_url ? (
                <img
                  src={e.image_url}
                  alt={e.name}
                  className="h-full w-full object-contain p-3"
                  fetchPriority="high"
                />
              ) : (
                <div className="flex h-full w-full flex-col items-center justify-center gap-3 bg-muted px-6 text-center text-muted-foreground">
                  <Package className="size-14 text-primary/40" />
                  <p className="font-serif text-lg font-bold text-primary">{e.name}</p>
                  <p className="font-mono text-xs text-muted-foreground">
                    {e.brand ? `${e.brand} • ` : ""}SKU {e.sku}
                  </p>
                </div>
              )}
            </div>
          </div>
          <div className="lg:col-span-5">
            <div className="flex flex-wrap gap-2">
              <span className="rounded bg-gold px-2 py-0.5 text-xs font-bold text-primary">
                {e.condition}
              </span>
              {e.warranty && (
                <span className="rounded bg-success-container px-2 py-0.5 text-xs font-bold text-success">
                  {e.warranty}
                </span>
              )}
              <span className="font-mono text-xs text-muted-foreground">SKU: {e.sku}</span>
            </div>
            <h1 className="mt-3 text-3xl font-bold text-primary md:text-4xl">{e.name}</h1>
            <p className="mt-2 text-sm text-muted-foreground">
              Marca: {e.brand} • Modelo: {e.model} •{" "}
              {e.stock > 0
                ? `Estoque disponível: ${e.stock} unidade${e.stock === 1 ? "" : "s"}`
                : "Disponibilidade sob consulta"}
            </p>
            <div className="mt-6 rounded-lg border border-border bg-card p-5">
              <p className="font-serif text-lg font-bold text-primary">
                Valor negociado diretamente pelo vendedor
              </p>
              <p className="text-sm text-muted-foreground">
                Solicite sua proposta comercial em PDF sem necessidade de cadastro ou senha.
              </p>
              <ul className="mt-4 space-y-2 text-sm">
                <li className="flex gap-2">
                  <CheckCircle2 className="size-4 shrink-0 text-success" /> Pagamento em 50% na
                  confirmação + 50% na entrega
                </li>
                <li className="flex gap-2">
                  <Truck className="size-4 shrink-0 text-gold-deep" /> Transporte negociado à parte
                  por conta do comprador
                </li>
                <li className="flex gap-2">
                  <CreditCard className="size-4 shrink-0 text-primary" /> Aceita PIX, Cartão de
                  Crédito ou Débito
                </li>
              </ul>
              <button
                onClick={() => setOpen(true)}
                className="mt-5 inline-flex h-12 w-full items-center justify-center gap-2 rounded-md bg-whatsapp font-bold uppercase text-whatsapp-foreground hover:opacity-90"
              >
                <MessageCircle className="size-5" /> Solicitar proposta pelo WhatsApp
              </button>
            </div>
            <Link
              to="/"
              className="mt-4 inline-block text-sm font-bold text-gold-deep hover:underline"
            >
              ← Voltar para o catálogo completo
            </Link>
          </div>
        </div>
        <section className="mt-12 rounded-lg border border-border bg-card p-6">
          <h2 className="text-2xl font-bold text-primary">Descrição Técnica e Especificações</h2>
          <p className="mt-3 max-w-3xl text-foreground/85">{e.description}</p>
          <dl className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
            {[
              ["Categoria", e.category],
              ["Subcategoria", subcategoryOf(e)],
              ["Marca / Modelo", `${e.brand} • ${e.model}`],
              ["Dimensões (L x P x A)", e.dimensions],
              ["Especificação", e.spec],
              ["Condição", e.condition],
            ].map(([k, v]) => (
              <div key={k} className="rounded-md bg-muted p-4">
                <dt className="text-xs font-bold uppercase tracking-wide text-muted-foreground">
                  {k}
                </dt>
                <dd className="mt-1 font-bold text-primary">{v}</dd>
              </div>
            ))}
          </dl>
        </section>
      </main>
      <StoreFooter />
      <QuoteDialog equipment={e} open={open} onOpenChange={setOpen} />
    </div>
  );
}
