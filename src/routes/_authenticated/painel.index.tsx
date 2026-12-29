import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { ArrowRight, Archive, FilePlus2, MessageCircle, Search } from "lucide-react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { Badge, ProposalStatusBadge, proposalStatus } from "@/components/claumaq/StatusBadge";
import {
  createProposalFromRequest,
  meQuery,
  proposalsQuery,
  requestsQuery,
  type QuoteRequest,
} from "@/lib/panel";
import {
  formatBRL,
  formatDateTime,
  proposalCode,
  orderCode,
  requestCode,
  splitInstallments,
  whatsappLink,
} from "@/lib/claumaq";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/")({ component: Overview });

function Overview() {
  const { data: requests = [] } = useQuery(requestsQuery());
  const { data: proposals = [] } = useQuery(proposalsQuery());
  const { data: me } = useQuery(meQuery());
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [tab, setTab] = useState<"todas" | "nova" | "proposta">("todas");
  const [q, setQ] = useState("");
  const [busy, setBusy] = useState<string | null>(null);

  const orders = proposals.filter((p) => p.status === "aprovada");
  const pending = proposals.filter((p) => p.status === "pendente");
  const delivered = orders.filter(
    (p) => p.order_stage === "entregue" || p.order_stage === "concluido",
  );
  let sold = 0,
    received = 0;
  for (const p of orders) {
    const s = splitInstallments(p.quantity, Number(p.unit_price));
    sold += s.total;
    if (p.inst1_paid_at) received += s.first;
    if (p.inst2_paid_at) received += s.second;
  }
  const stageCount = (k: string) => orders.filter((p) => p.order_stage === k).length;

  const list = requests.filter(
    (r) =>
      (tab === "todas" || r.status === tab) &&
      (!q ||
        `${r.customer_name} ${r.whatsapp} ${r.protocol}`.toLowerCase().includes(q.toLowerCase())),
  );

  async function toProposal(r: QuoteRequest) {
    if (!me) return;
    setBusy(r.id);
    try {
      const id = await createProposalFromRequest(r, me.id, me.name);
      await qc.invalidateQueries({ queryKey: ["requests"] });
      await qc.invalidateQueries({ queryKey: ["proposals"] });
      navigate({ to: "/painel/propostas/$id", params: { id } });
    } catch {
      toast.error("Não foi possível criar a proposta.");
    } finally {
      setBusy(null);
    }
  }
  async function archive(r: QuoteRequest) {
    await supabase.from("quote_requests").update({ status: "arquivada" }).eq("id", r.id);
    qc.invalidateQueries({ queryKey: ["requests"] });
  }

  return (
    <>
      <PageHeader
        title={me ? `Olá, ${me.name.split(" ")[0]}!` : "Painel do Vendedor"}
        subtitle={`${me?.roles.includes("admin") ? "Gestor" : "Vendedor"} • Gestão de solicitações, propostas comerciais, pedidos e recebimentos`}
        actions={
          <Button asChild>
            <Link to="/painel/propostas/nova">
              <FilePlus2 /> Nova Proposta
            </Link>
          </Button>
        }
      />
      <div className="space-y-8 p-6">
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
          <Kpi
            title="Total de Solicitações"
            value={String(requests.length)}
            note={`${requests.filter((r) => r.status === "nova").length} novas aguardando proposta`}
          />
          <Kpi
            title="Propostas em Negociação"
            value={String(pending.length)}
            note={`${proposals.length} criadas • ${orders.length} aprovadas`}
          />
          <Kpi
            title="Pedidos em Andamento"
            value={String(orders.length - delivered.length)}
            note={`${stageCount("confirmado")} confirmados • ${stageCount("aguardando_pgto")} ag. pgto • ${stageCount("preparacao")} prep. • ${stageCount("transporte")} transp.`}
          />
          <Kpi
            title={`Vendas Realizadas (${delivered.length} entregues)`}
            value={formatBRL(sold)}
            note={`Recebido: ${formatBRL(received)} • Pendente: ${formatBRL(sold - received)}`}
            highlight
          />
        </div>

        <section className="rounded-lg border border-border bg-card">
          <div className="flex flex-col gap-3 border-b border-border p-5 md:flex-row md:items-center md:justify-between">
            <div>
              <h2 className="text-xl font-bold text-primary">
                Solicitações Recebidas da Loja Virtual
              </h2>
              <p className="text-sm text-muted-foreground">
                Converta solicitações em propostas comerciais com 50% + 50% e frete separado
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <label className="relative">
                <Search className="absolute left-2.5 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
                <input
                  value={q}
                  onChange={(e) => setQ(e.target.value)}
                  placeholder="Buscar cliente ou WhatsApp"
                  className="h-9 rounded-md border border-input bg-background pl-8 pr-3 text-sm"
                />
              </label>
              {(["todas", "nova", "proposta"] as const).map((t) => (
                <button
                  key={t}
                  onClick={() => setTab(t)}
                  className={`rounded-md px-3 py-1.5 text-sm font-bold ${tab === t ? "bg-primary text-primary-foreground" : "bg-muted text-muted-foreground"}`}
                >
                  {t === "todas" ? "Todas" : t === "nova" ? "Novas" : "Com proposta"}
                </button>
              ))}
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
                <tr>
                  <th className="px-4 py-3">Protocolo</th>
                  <th className="px-4 py-3">Cliente & WhatsApp</th>
                  <th className="px-4 py-3">Equipamento</th>
                  <th className="px-4 py-3">Destino / CEP</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3 text-right">Ação</th>
                </tr>
              </thead>
              <tbody>
                {list.length === 0 && (
                  <tr>
                    <td colSpan={6} className="px-4 py-10 text-center text-muted-foreground">
                      Nenhuma solicitação por aqui ainda.
                    </td>
                  </tr>
                )}
                {list.map((r) => (
                  <tr key={r.id} className="border-t border-border">
                    <td className="px-4 py-3">
                      <p className="font-mono text-xs font-bold">{requestCode(r.protocol)}</p>
                      <p className="text-xs text-muted-foreground">
                        {formatDateTime(r.created_at)}
                      </p>
                    </td>
                    <td className="px-4 py-3">
                      <p className="font-bold">{r.customer_name}</p>
                      <a
                        href={whatsappLink(
                          r.whatsapp,
                          `Olá ${r.customer_name}! Aqui é da CLAUMAQ, recebemos sua solicitação.`,
                        )}
                        target="_blank"
                        rel="noreferrer"
                        className="inline-flex items-center gap-1 text-xs font-bold text-whatsapp hover:underline"
                      >
                        <MessageCircle className="size-3" /> {r.whatsapp}
                      </a>
                    </td>
                    <td className="px-4 py-3">
                      {r.quantity}x {r.equipment_name}
                    </td>
                    <td className="px-4 py-3 text-muted-foreground">
                      {[r.city, r.uf].filter(Boolean).join("/") || "—"}
                      {r.cep ? ` • ${r.cep}` : ""}
                    </td>
                    <td className="px-4 py-3">
                      {r.status === "nova" ? (
                        <Badge t="gold">Nova</Badge>
                      ) : r.status === "proposta" ? (
                        <Badge t="green">Proposta criada</Badge>
                      ) : (
                        <Badge t="gray">Arquivada</Badge>
                      )}
                    </td>
                    <td className="px-4 py-3 text-right">
                      {r.status === "nova" && (
                        <div className="flex justify-end gap-1">
                          <Button size="sm" disabled={busy === r.id} onClick={() => toProposal(r)}>
                            Criar proposta
                          </Button>
                          <Button
                            size="sm"
                            variant="ghost"
                            onClick={() => archive(r)}
                            aria-label="Arquivar"
                          >
                            <Archive />
                          </Button>
                        </div>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>

        <section className="rounded-lg border border-border bg-card p-5">
          <div className="mb-4 flex flex-wrap items-end justify-between gap-2">
            <div>
              <h2 className="text-xl font-bold text-primary">
                Gestão de Propostas Comerciais e Pedidos
              </h2>
              <p className="text-sm text-muted-foreground">
                Propostas pendentes, vencidas, pedidos aprovados e linha do tempo de 15 etapas.
              </p>
            </div>
            <Link
              to="/painel/propostas"
              className="text-sm font-bold text-gold-deep hover:underline"
            >
              Ver todas →
            </Link>
          </div>
          <div className="grid gap-3 md:grid-cols-3">
            {proposals.slice(0, 6).map((p) => (
              <Link
                key={p.id}
                to="/painel/propostas/$id"
                params={{ id: p.id }}
                className="rounded-md border border-border p-4 transition hover:border-gold"
              >
                <div className="flex items-center justify-between gap-2">
                  <span className="font-mono text-xs font-bold">
                    {p.status === "aprovada" ? orderCode(p.order_number) : proposalCode(p.number)}
                  </span>
                  <ProposalStatusBadge p={p} />
                </div>
                <p className="mt-2 font-bold">{p.customer_name}</p>
                <p className="text-xs text-muted-foreground">{p.whatsapp}</p>
                <p className="mt-2 text-sm">
                  {p.quantity}x {p.equipment_name}
                </p>
                <p className="text-xs text-muted-foreground">
                  Equip.: {formatBRL(p.quantity * Number(p.unit_price))} • Frete:{" "}
                  {formatBRL(p.freight_value)}
                </p>
                <p className="mt-2 flex items-center gap-1 text-xs font-bold text-gold-deep">
                  {proposalStatus(p).key === "vencida"
                    ? "Renovar validade e reenviar"
                    : "Gerenciar proposta e pagamentos"}{" "}
                  <ArrowRight className="size-3" />
                </p>
              </Link>
            ))}
            {proposals.length === 0 && (
              <p className="text-sm text-muted-foreground">Nenhuma proposta criada ainda.</p>
            )}
          </div>
        </section>
      </div>
    </>
  );
}

function Kpi({
  title,
  value,
  note,
  highlight,
}: {
  title: string;
  value: string;
  note: string;
  highlight?: boolean;
}) {
  return (
    <div
      className={`rounded-lg border p-5 ${highlight ? "border-primary bg-primary text-primary-foreground" : "border-border bg-card"}`}
    >
      <p
        className={`text-xs font-bold uppercase tracking-wide ${highlight ? "text-gold" : "text-muted-foreground"}`}
      >
        {title}
      </p>
      <p className={`mt-2 font-serif text-3xl font-bold ${highlight ? "" : "text-primary"}`}>
        {value}
      </p>
      <p className={`mt-1 text-xs ${highlight ? "opacity-80" : "text-muted-foreground"}`}>{note}</p>
    </div>
  );
}
