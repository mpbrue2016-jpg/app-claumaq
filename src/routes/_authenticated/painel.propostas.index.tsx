import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { FilePlus2 } from "lucide-react";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { ProposalStatusBadge, proposalStatus } from "@/components/claumaq/StatusBadge";
import { proposalsQuery } from "@/lib/panel";
import { formatBRL, formatDate, orderCode, proposalCode } from "@/lib/claumaq";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/propostas/")({
  component: ProposalsList,
});

const FILTERS = [
  ["todos", "Todos"],
  ["pendente", "Aguardando"],
  ["vencida", "Vencidas"],
  ["aprovado", "Pedidos"],
  ["transporte", "Em transporte"],
  ["entregue", "Entregues"],
  ["cancelada", "Canceladas"],
] as const;

function ProposalsList() {
  const { data = [], isLoading } = useQuery(proposalsQuery());
  const [f, setF] = useState<string>("todos");
  const list = data.filter((p) => f === "todos" || proposalStatus(p).key === f);
  return (
    <>
      <PageHeader
        title="Propostas & Pedidos"
        subtitle="Propostas comerciais, pedidos aprovados, pagamentos e entregas"
        actions={
          <Button asChild>
            <Link to="/painel/propostas/nova">
              <FilePlus2 /> Nova Proposta
            </Link>
          </Button>
        }
      />
      <div className="p-6">
        <div className="mb-4 flex flex-wrap gap-2">
          {FILTERS.map(([k, l]) => (
            <button
              key={k}
              onClick={() => setF(k)}
              className={`rounded-md px-3 py-1.5 text-sm font-bold ${f === k ? "bg-primary text-primary-foreground" : "bg-muted text-muted-foreground"}`}
            >
              {l}
            </button>
          ))}
        </div>
        <div className="overflow-x-auto rounded-lg border border-border bg-card">
          <table className="w-full text-sm">
            <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
              <tr>
                <th className="px-4 py-3">Documento</th>
                <th className="px-4 py-3">Cliente</th>
                <th className="px-4 py-3">Equipamento</th>
                <th className="px-4 py-3">Equip.</th>
                <th className="px-4 py-3">Frete</th>
                <th className="px-4 py-3">Validade</th>
                <th className="px-4 py-3">Status</th>
              </tr>
            </thead>
            <tbody>
              {isLoading && (
                <tr>
                  <td colSpan={7} className="px-4 py-8 text-center text-muted-foreground">
                    Carregando...
                  </td>
                </tr>
              )}
              {!isLoading && list.length === 0 && (
                <tr>
                  <td colSpan={7} className="px-4 py-10 text-center text-muted-foreground">
                    Nenhum registro.
                  </td>
                </tr>
              )}
              {list.map((p) => (
                <tr key={p.id} className="border-t border-border hover:bg-muted/50">
                  <td className="px-4 py-3">
                    <Link
                      to="/painel/propostas/$id"
                      params={{ id: p.id }}
                      className="font-mono text-xs font-bold text-primary hover:underline"
                    >
                      {proposalCode(p.number)}
                    </Link>
                    {p.order_number && (
                      <p className="font-mono text-xs text-muted-foreground">
                        {orderCode(p.order_number)}
                      </p>
                    )}
                  </td>
                  <td className="px-4 py-3">
                    <p className="font-bold">{p.customer_name}</p>
                    <p className="text-xs text-muted-foreground">{p.whatsapp}</p>
                  </td>
                  <td className="px-4 py-3">
                    {p.quantity}x {p.equipment_name}
                  </td>
                  <td className="px-4 py-3 font-mono">
                    {formatBRL(p.quantity * Number(p.unit_price))}
                  </td>
                  <td className="px-4 py-3 font-mono">{formatBRL(p.freight_value)}</td>
                  <td className="px-4 py-3">{formatDate(p.valid_until)}</td>
                  <td className="px-4 py-3">
                    <ProposalStatusBadge p={p} />
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}
