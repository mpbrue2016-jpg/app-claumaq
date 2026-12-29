import { isExpired, ORDER_STAGES } from "@/lib/claumaq";
import type { Proposal } from "@/lib/panel";

const tone = {
  navy: "bg-primary-container text-primary",
  gold: "bg-gold-container text-gold-deep",
  green: "bg-success-container text-success",
  red: "bg-destructive/10 text-destructive",
  gray: "bg-muted text-muted-foreground",
};

export function Badge({ t, children }: { t: keyof typeof tone; children: React.ReactNode }) {
  return (
    <span className={`inline-flex rounded px-2 py-0.5 text-xs font-bold ${tone[t]}`}>
      {children}
    </span>
  );
}

export function proposalStatus(p: Proposal): { label: string; t: keyof typeof tone; key: string } {
  if (p.status === "cancelada") return { label: "Cancelada", t: "gray", key: "cancelada" };
  if (p.status === "pendente")
    return isExpired(p.status, p.valid_until)
      ? { label: "Proposta Vencida", t: "red", key: "vencida" }
      : { label: "Aguardando Aprovação", t: "gold", key: "pendente" };
  const stage = ORDER_STAGES.find((s) => s.value === p.order_stage);
  if (p.order_stage === "entregue" || p.order_stage === "concluido")
    return { label: stage?.label ?? "Entregue", t: "green", key: "entregue" };
  if (p.order_stage === "transporte")
    return { label: "Em Transporte", t: "navy", key: "transporte" };
  return {
    label: p.inst1_paid_at ? "50% Inicial Pago" : (stage?.label ?? "Pedido Aprovado"),
    t: "navy",
    key: "aprovado",
  };
}

export function ProposalStatusBadge({ p }: { p: Proposal }) {
  const s = proposalStatus(p);
  return <Badge t={s.t}>{s.label}</Badge>;
}
