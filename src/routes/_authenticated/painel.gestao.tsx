import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { Search, Sheet } from "lucide-react";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { ProposalStatusBadge, proposalStatus } from "@/components/claumaq/StatusBadge";
import { proposalsQuery } from "@/lib/panel";
import { formatBRL, onlyDigits, orderCode, proposalCode, splitInstallments } from "@/lib/claumaq";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/gestao")({ component: Management });

function Management() {
  const { data = [] } = useQuery(proposalsQuery());
  const [q, setQ] = useState("");
  const [st, setSt] = useState("");
  const list = data.filter((p) => {
    if (st && proposalStatus(p).key !== st) return false;
    if (!q) return true;
    const t = q.toLowerCase();
    const d = onlyDigits(q);
    return (
      p.customer_name.toLowerCase().includes(t) ||
      (d.length > 2 && onlyDigits(p.whatsapp).includes(d)) ||
      String(p.number).includes(t) ||
      String(p.order_number ?? "").includes(t)
    );
  });
  const orders = data.filter((p) => p.status === "aprovada");
  const second = orders
    .filter((p) => !p.inst2_paid_at)
    .reduce((a, p) => a + splitInstallments(p.quantity, Number(p.unit_price)).second, 0);

  function exportCsv() {
    const rows = [
      [
        "Documento",
        "Pedido",
        "Cliente",
        "WhatsApp",
        "Equipamento",
        "Qtd",
        "Total equipamentos",
        "Frete",
        "Status",
        "1a parcela",
        "2a parcela",
      ],
    ];
    for (const p of list) {
      const s = splitInstallments(p.quantity, Number(p.unit_price));
      rows.push([
        proposalCode(p.number),
        orderCode(p.order_number),
        p.customer_name,
        p.whatsapp,
        p.equipment_name,
        String(p.quantity),
        s.total.toFixed(2),
        Number(p.freight_value).toFixed(2),
        proposalStatus(p).label,
        p.inst1_paid_at ? "Pago" : "Pendente",
        p.inst2_paid_at ? "Pago" : "Pendente",
      ]);
    }
    const csv = rows.map((r) => r.map((c) => `"${c.replace(/"/g, '""')}"`).join(";")).join("\n");
    const url = URL.createObjectURL(new Blob(["\ufeff" + csv], { type: "text/csv;charset=utf-8" }));
    const a = document.createElement("a");
    a.href = url;
    a.download = "relatorio-claumaq.csv";
    a.click();
    URL.revokeObjectURL(url);
  }

  return (
    <>
      <PageHeader
        title="Gestão Comercial e Relatórios"
        subtitle="Pesquisa por WhatsApp, propostas vencidas, pedidos aprovados, pagamentos e entregas"
        actions={
          <Button variant="outline" onClick={exportCsv}>
            <Sheet /> Gerar Relatório
          </Button>
        }
      />
      <div className="space-y-6 p-6">
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
          <K
            t="Propostas Vencidas"
            v={String(data.filter((p) => proposalStatus(p).key === "vencida").length)}
            n="Necessitam reenvio"
          />
          <K t="Pedidos Aprovados" v={String(orders.length)} n="Valores travados" />
          <K t="2ª Parcela (50% Entrega)" v={formatBRL(second)} n="A receber na entrega" />
          <K
            t="Entregas em Transporte"
            v={String(orders.filter((p) => p.order_stage === "transporte").length)}
            n="Frete independente"
          />
        </div>
        <div className="flex flex-wrap gap-3 rounded-lg border border-border bg-card p-4">
          <label className="relative min-w-64 flex-1">
            <Search className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
            <input
              value={q}
              onChange={(e) => setQ(e.target.value)}
              placeholder="Consultar cliente por WhatsApp, nome ou nº"
              className="h-10 w-full rounded-md border border-input bg-background pl-9 pr-3 text-sm"
            />
          </label>
          <select
            value={st}
            onChange={(e) => setSt(e.target.value)}
            className="h-10 rounded-md border border-input bg-background px-3 text-sm"
            aria-label="Status Comercial"
          >
            <option value="">Todos os status</option>
            <option value="pendente">Proposta Pendente</option>
            <option value="vencida">Proposta Vencida</option>
            <option value="aprovado">Pedido Aprovado</option>
            <option value="transporte">Em Transporte</option>
            <option value="entregue">Entregue</option>
          </select>
          <Button
            variant="ghost"
            onClick={() => {
              setQ("");
              setSt("");
            }}
          >
            Limpar Filtros
          </Button>
        </div>
        <div className="overflow-x-auto rounded-lg border border-border bg-card">
          <div className="border-b border-border px-4 py-3 font-bold text-primary">
            Registros Comerciais ({list.length})
          </div>
          <table className="w-full text-sm">
            <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
              <tr>
                <th className="px-4 py-3">Documento</th>
                <th className="px-4 py-3">Cliente & WhatsApp</th>
                <th className="px-4 py-3">Equipamentos</th>
                <th className="px-4 py-3">Frete</th>
                <th className="px-4 py-3">Status</th>
                <th className="px-4 py-3" />
              </tr>
            </thead>
            <tbody>
              {list.map((p) => (
                <tr key={p.id} className="border-t border-border">
                  <td className="px-4 py-3 font-mono text-xs font-bold">
                    {p.order_number ? orderCode(p.order_number) : proposalCode(p.number)}
                  </td>
                  <td className="px-4 py-3">
                    <p className="font-bold">{p.customer_name}</p>
                    <p className="text-xs text-muted-foreground">{p.whatsapp}</p>
                  </td>
                  <td className="px-4 py-3">
                    {p.quantity}x {p.equipment_name} •{" "}
                    {formatBRL(p.quantity * Number(p.unit_price))}
                    {p.inst1_method ? ` (${p.inst1_method})` : ""}
                  </td>
                  <td className="px-4 py-3 text-xs">
                    {p.carrier || "A definir"} • {formatBRL(p.freight_value)}
                    <br />
                    <span className="text-muted-foreground">Pago pelo comprador</span>
                  </td>
                  <td className="px-4 py-3">
                    <ProposalStatusBadge p={p} />
                  </td>
                  <td className="px-4 py-3 text-right">
                    <Link
                      to="/painel/propostas/$id"
                      params={{ id: p.id }}
                      className="text-xs font-bold text-gold-deep hover:underline"
                    >
                      Abrir Documento / Pagamentos
                    </Link>
                  </td>
                </tr>
              ))}
              {list.length === 0 && (
                <tr>
                  <td colSpan={6} className="px-4 py-10 text-center text-muted-foreground">
                    Nenhum registro encontrado.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}

function K({ t, v, n }: { t: string; v: string; n: string }) {
  return (
    <div className="rounded-lg border border-border bg-card p-5">
      <p className="text-xs font-bold uppercase tracking-wide text-muted-foreground">{t}</p>
      <p className="mt-2 font-serif text-3xl font-bold text-primary">{v}</p>
      <p className="text-xs text-muted-foreground">{n}</p>
    </div>
  );
}
