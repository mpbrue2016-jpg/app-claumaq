export const COMPANY = {
  name: "CLAUMAQ Equipamentos",
  city: "Osasco/SP",
  cnpj: "67.148.308/0001-50",
  whatsapp: "(11) 98520-2203",
  whatsappDigits: "5511985202203",
  phone: "(11) 3683-5462",
};

export const CONDITIONS = ["Novo", "Usado Revisado"] as const;

export const PAYMENT_METHODS = ["PIX", "Cartão de Crédito", "Cartão de Débito"] as const;

export const ORDER_STAGES = [
  { value: "confirmado", label: "Pedido confirmado" },
  { value: "aguardando_pgto", label: "Aguardando pagamento" },
  { value: "preparacao", label: "Em preparação" },
  { value: "transporte", label: "Em transporte" },
  { value: "entregue", label: "Entregue" },
  { value: "concluido", label: "Concluído" },
] as const;

export const TIMELINE_STEPS = [
  "Solicitação recebida pela loja",
  "Proposta criada",
  "Proposta enviada pelo WhatsApp",
  "Proposta aprovada pelo comprador",
  "Pedido gerado",
  "1ª parcela (50%) recebida",
  "Separação do equipamento",
  "Revisão técnica concluída",
  "Frete negociado",
  "Transportadora contratada",
  "Coleta realizada",
  "Em transporte",
  "Entregue ao comprador",
  "2ª parcela (50%) recebida",
  "Pedido concluído",
] as const;

const brl = new Intl.NumberFormat("pt-BR", { style: "currency", currency: "BRL" });
export const formatBRL = (v: number | string | null | undefined) => brl.format(Number(v ?? 0));

export function formatDate(d: string | Date | null | undefined) {
  if (!d) return "—";
  const date = typeof d === "string" ? new Date(d.length === 10 ? `${d}T12:00:00` : d) : d;
  return date.toLocaleDateString("pt-BR");
}

export function formatDateTime(d: string | null | undefined) {
  if (!d) return "—";
  return new Date(d).toLocaleString("pt-BR", { dateStyle: "short", timeStyle: "short" });
}

/** Equipment total is split 50% on order confirmation + 50% on delivery. Freight is never included. */
export function splitInstallments(quantity: number, unitPrice: number) {
  const totalCents = Math.round(quantity * unitPrice * 100);
  const first = Math.ceil(totalCents / 2);
  return { total: totalCents / 100, first: first / 100, second: (totalCents - first) / 100 };
}

/** A pending proposal past its validity date counts as expired. */
export function isExpired(status: string, validUntil: string, today: Date = new Date()) {
  if (status !== "pendente") return false;
  const t = today.toISOString().slice(0, 10);
  return validUntil < t;
}

export function proposalCode(n: number | bigint) {
  return `PROP-2026-${String(n).padStart(4, "0")}`;
}
export function orderCode(n: number | bigint | null) {
  return n == null ? "—" : `PED-2026-${String(n).padStart(4, "0")}`;
}
export function requestCode(n: number | bigint) {
  return `SOL-${String(n).padStart(4, "0")}`;
}

export function onlyDigits(s: string) {
  return s.replace(/\D/g, "");
}

export function whatsappLink(phone: string, text: string) {
  let d = onlyDigits(phone);
  if (d.length <= 11) d = `55${d}`;
  return `https://wa.me/${d}?text=${encodeURIComponent(text)}`;
}

export function companyWhatsappLink(text: string) {
  return `https://wa.me/${COMPANY.whatsappDigits}?text=${encodeURIComponent(text)}`;
}
