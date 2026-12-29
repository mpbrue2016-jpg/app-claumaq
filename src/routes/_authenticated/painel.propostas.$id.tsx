import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import {
  CheckCircle2,
  Circle,
  FileDown,
  MessageCircle,
  RefreshCw,
  Save,
  XCircle,
} from "lucide-react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { ProposalStatusBadge } from "@/components/claumaq/StatusBadge";
import { ProposalDocument } from "@/components/claumaq/ProposalDocument";
import { InvoiceCard } from "@/components/claumaq/InvoiceCard";
import { meQuery, proposalQuery, type Proposal } from "@/lib/panel";
import { supabase } from "@/integrations/supabase/client";
import type { TablesUpdate } from "@/integrations/supabase/types";
import {
  formatBRL,
  formatDate,
  formatDateTime,
  isExpired,
  ORDER_STAGES,
  orderCode,
  PAYMENT_METHODS,
  proposalCode,
  splitInstallments,
  TIMELINE_STEPS,
  whatsappLink,
} from "@/lib/claumaq";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/propostas/$id")({
  head: () => ({
    meta: [
      { title: "Proposta, pedido e nota fiscal — CLAUMAQ" },
      {
        name: "description",
        content: "Gerencie a proposta, os pagamentos e a nota fiscal do pedido CLAUMAQ.",
      },
      { property: "og:title", content: "Proposta, pedido e nota fiscal — CLAUMAQ" },
      { property: "og:description", content: "Gestão comercial e documentos do pedido CLAUMAQ." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: Editor,
});

type Draft = Pick<
  Proposal,
  | "customer_name"
  | "whatsapp"
  | "address"
  | "cep"
  | "document"
  | "equipment_name"
  | "equipment_details"
  | "quantity"
  | "unit_price"
  | "carrier"
  | "freight_mode"
  | "freight_value"
  | "freight_deadline"
  | "freight_notes"
  | "valid_until"
>;

function Editor() {
  const { id } = Route.useParams();
  const { data, isLoading } = useQuery(proposalQuery(id));
  const { data: me } = useQuery(meQuery());
  const qc = useQueryClient();
  const [d, setD] = useState<Draft | null>(null);
  const p = data?.proposal;

  useEffect(() => {
    if (p)
      setD({
        customer_name: p.customer_name,
        whatsapp: p.whatsapp,
        address: p.address,
        cep: p.cep,
        document: p.document,
        equipment_name: p.equipment_name,
        equipment_details: p.equipment_details,
        quantity: p.quantity,
        unit_price: p.unit_price,
        carrier: p.carrier,
        freight_mode: p.freight_mode,
        freight_value: p.freight_value,
        freight_deadline: p.freight_deadline,
        freight_notes: p.freight_notes,
        valid_until: p.valid_until,
      });
  }, [p]);

  if (isLoading) return <div className="p-10 text-muted-foreground">Carregando...</div>;
  if (!p || !d)
    return (
      <div className="p-10">
        Proposta não encontrada.{" "}
        <Link to="/painel/propostas" className="font-bold text-gold-deep">
          Voltar
        </Link>
      </div>
    );

  const actor = me?.name ?? "Vendedor";
  const merged = { ...p, ...d };
  const s = splitInstallments(Number(d.quantity), Number(d.unit_price));
  const done = new Set(data.events.map((e) => e.label));
  const isOrder = p.status === "aprovada";

  async function update(patch: TablesUpdate<"proposals">, event?: string, ok?: string) {
    const { error } = await supabase.from("proposals").update(patch).eq("id", id);
    if (error) return void toast.error("Não foi possível salvar.");
    if (event)
      await supabase.from("proposal_events").insert({ proposal_id: id, label: event, actor });
    await qc.invalidateQueries({ queryKey: ["proposals"] });
    if (ok) toast.success(ok);
  }
  const set = <K extends keyof Draft>(k: K, v: Draft[K]) => setD({ ...d, [k]: v });
  const save = () =>
    update(
      {
        ...d,
        quantity: Number(d.quantity) || 1,
        unit_price: Number(d.unit_price) || 0,
        freight_value: Number(d.freight_value) || 0,
      },
      undefined,
      "Proposta salva",
    );
  async function saveInvoice(patch: TablesUpdate<"proposals">, event?: string, ok?: string) {
    const { data: saved, error } = await supabase
      .from("proposals")
      .update(patch)
      .eq("id", id)
      .eq("status", "aprovada")
      .select("id")
      .maybeSingle();
    if (error || !saved) throw new Error("Não foi possível salvar a nota no pedido.");
    if (event) {
      const { error: eventError } = await supabase
        .from("proposal_events")
        .insert({ proposal_id: id, label: event, actor });
      if (eventError) toast.warning("Nota salva, mas não foi possível registrar o histórico.");
    }
    await qc.invalidateQueries({ queryKey: ["proposals"] });
    if (ok) toast.success(ok);
  }

  async function sendWhatsapp() {
    await save();
    const code = isOrder ? orderCode(p!.order_number) : proposalCode(p!.number);
    const msg = `Olá ${d!.customer_name}! Segue a ${isOrder ? "confirmação do pedido" : "proposta comercial"} ${code} da CLAUMAQ Equipamentos:\n\n*${d!.quantity}x ${d!.equipment_name}*\nTotal equipamentos: ${formatBRL(s.total)}\n• 1ª parcela (50% na confirmação): ${formatBRL(s.first)}\n• 2ª parcela (50% na entrega): ${formatBRL(s.second)}\n\nFrete (pago à parte pelo comprador): ${formatBRL(d!.freight_value)}${d!.carrier ? ` • ${d!.carrier}` : ""}\nFormas: PIX, Cartão de Crédito ou Débito.${isOrder ? "" : `\nValidade: ${formatDate(d!.valid_until)}`}`;
    window.open(whatsappLink(d!.whatsapp, msg), "_blank", "noopener");
    if (!done.has("Proposta enviada pelo WhatsApp"))
      await update({}, "Proposta enviada pelo WhatsApp");
  }

  async function pay(n: 1 | 2, method: string, receipt: string) {
    if (!method) return void toast.error("Escolha a forma de pagamento.");
    const patch: TablesUpdate<"proposals"> =
      n === 1
        ? { inst1_method: method, inst1_receipt: receipt, inst1_paid_at: new Date().toISOString() }
        : { inst2_method: method, inst2_receipt: receipt, inst2_paid_at: new Date().toISOString() };
    await update(
      patch,
      n === 1 ? "1ª parcela (50%) recebida" : "2ª parcela (50%) recebida",
      "Pagamento registrado",
    );
  }

  return (
    <>
      <PageHeader
        title={`${proposalCode(p.number)}${p.order_number ? ` • ${orderCode(p.order_number)}` : ""}`}
        subtitle="Proposta Comercial, Transporte e Pagamentos"
        actions={
          <>
            <Button variant="outline" onClick={() => window.print()}>
              <FileDown /> Gerar PDF
            </Button>
            <Button
              className="bg-whatsapp text-whatsapp-foreground hover:bg-whatsapp/90"
              onClick={sendWhatsapp}
            >
              <MessageCircle /> Enviar pelo WhatsApp
            </Button>
            {p.status === "pendente" && (
              <Button
                onClick={async () => {
                  await save();
                  await update({ status: "aprovada" }, "Proposta aprovada pelo comprador");
                  await update({}, "Pedido gerado", "Pedido gerado!");
                }}
              >
                <CheckCircle2 /> Converter em Pedido
              </Button>
            )}
          </>
        }
      />
      <div className="no-print grid gap-6 p-6 xl:grid-cols-[minmax(0,1fr)_340px]">
        <div className="space-y-6">
          <Card
            title="1. Equipamento e Condição 50% + 50%"
            right={
              <span className="flex items-center gap-2 text-xs text-muted-foreground">
                <ProposalStatusBadge p={p} /> Emissão: {formatDate(p.created_at)}
              </span>
            }
          >
            <div className="grid gap-4 sm:grid-cols-2">
              <F label="Comprador" v={d.customer_name} on={(v) => set("customer_name", v)} />
              <F label="WhatsApp" v={d.whatsapp} on={(v) => set("whatsapp", v)} />
              <F
                label="Endereço / Bairro / Cidade-UF"
                v={d.address}
                on={(v) => set("address", v)}
              />
              <div className="grid grid-cols-2 gap-3">
                <F label="CEP" v={d.cep} on={(v) => set("cep", v)} />
                <F label="CNPJ / CPF" v={d.document} on={(v) => set("document", v)} />
              </div>
              <F label="Equipamento" v={d.equipment_name} on={(v) => set("equipment_name", v)} />
              <F
                label="Especificações"
                v={d.equipment_details}
                on={(v) => set("equipment_details", v)}
              />
              <F
                label="Quantidade"
                type="number"
                v={String(d.quantity)}
                on={(v) => set("quantity", Number(v))}
              />
              <F
                label="Valor unitário negociado (R$)"
                type="number"
                v={String(d.unit_price)}
                on={(v) => set("unit_price", Number(v))}
              />
              <div className="grid grid-cols-[minmax(0,1fr)_auto] items-end gap-2">
                <F
                  label="Validade da proposta"
                  type="date"
                  v={d.valid_until}
                  on={(v) => set("valid_until", v)}
                />
                {isExpired(p.status, p.valid_until) && (
                  <Button
                    variant="outline"
                    onClick={() => {
                      const v = new Date(Date.now() + 8 * 864e5).toISOString().slice(0, 10);
                      set("valid_until", v);
                      update({ valid_until: v }, undefined, "Validade renovada por 8 dias");
                    }}
                  >
                    <RefreshCw /> Renovar
                  </Button>
                )}
              </div>
            </div>
            <div className="mt-5 grid gap-3 sm:grid-cols-3">
              <Sum l="Total dos Equipamentos" v={formatBRL(s.total)} strong />
              <Sum l="1ª Parcela (50% na confirmação)" v={formatBRL(s.first)} />
              <Sum l="2ª Parcela (50% na entrega)" v={formatBRL(s.second)} />
            </div>
          </Card>

          <Card
            title="2. Negociação do Transporte (Separado)"
            right={
              <span className="rounded bg-gold-container px-2 py-0.5 text-xs font-bold text-gold-deep">
                Responsável: COMPRADOR
              </span>
            }
          >
            <p className="mb-4 text-sm text-muted-foreground">
              O transporte é pago pelo comprador e não entra nas parcelas de 50% do equipamento.
            </p>
            <div className="grid gap-4 sm:grid-cols-2">
              <F label="Transportadora" v={d.carrier} on={(v) => set("carrier", v)} />
              <F label="Modalidade" v={d.freight_mode} on={(v) => set("freight_mode", v)} />
              <F
                label="Valor do frete negociado (R$)"
                type="number"
                v={String(d.freight_value)}
                on={(v) => set("freight_value", Number(v))}
              />
              <F
                label="Prazo estimado"
                v={d.freight_deadline}
                on={(v) => set("freight_deadline", v)}
              />
              <div className="space-y-1.5 sm:col-span-2">
                <Label>Observações de entrega</Label>
                <Textarea
                  value={d.freight_notes}
                  onChange={(e) => set("freight_notes", e.target.value)}
                />
              </div>
            </div>
          </Card>
          <div className="flex justify-end gap-2">
            {p.status === "pendente" && (
              <Button
                variant="ghost"
                className="text-destructive"
                onClick={() =>
                  update({ status: "cancelada" }, "Proposta cancelada", "Proposta cancelada")
                }
              >
                <XCircle /> Cancelar proposta
              </Button>
            )}
            <Button onClick={save}>
              <Save /> Salvar alterações
            </Button>
          </div>

          <Card title="3. Registro de Pagamentos por Parcela">
            <p className="mb-4 text-sm text-muted-foreground">
              Registro manual para PIX, Cartão de Crédito ou Débito (sem armazenamento de dados de
              cartão).
            </p>
            {!isOrder ? (
              <p className="rounded-md bg-muted p-4 text-sm">
                Converta a proposta em pedido para registrar os pagamentos.
              </p>
            ) : (
              <div className="grid gap-4 md:grid-cols-2">
                <Installment
                  n={1}
                  label="1ª Parcela (50%)"
                  value={s.first}
                  method={p.inst1_method}
                  paidAt={p.inst1_paid_at}
                  receipt={p.inst1_receipt}
                  onPay={pay}
                />
                <Installment
                  n={2}
                  label="2ª Parcela (50% Entrega)"
                  value={s.second}
                  method={p.inst2_method}
                  paidAt={p.inst2_paid_at}
                  receipt={p.inst2_receipt}
                  onPay={pay}
                />
              </div>
            )}
          </Card>
          {isOrder && <InvoiceCard key={p.invoice_number ?? "new"} p={p} onUpdate={saveInvoice} />}
        </div>

        <div className="space-y-6">
          <Card title="Resumo Financeiro Separado">
            <div className="space-y-2 text-sm">
              <div className="flex justify-between">
                <span>Equipamentos (2x 50%)</span>
                <b className="font-mono">{formatBRL(s.total)}</b>
              </div>
              <div className="flex justify-between">
                <span>Frete (Pago pelo Comprador)</span>
                <b className="font-mono">{formatBRL(d.freight_value)}</b>
              </div>
              <p className="pt-2 text-xs text-muted-foreground">
                Valores exibidos separadamente conforme regra comercial CLAUMAQ.
              </p>
            </div>
          </Card>
          {isOrder && (
            <Card title="Etapa do pedido">
              <select
                value={p.order_stage ?? "confirmado"}
                onChange={(e) => {
                  const st = ORDER_STAGES.find((x) => x.value === e.target.value);
                  update({ order_stage: e.target.value }, undefined, `Pedido: ${st?.label}`);
                }}
                className="h-10 w-full rounded-md border border-input bg-background px-3 text-sm"
              >
                {ORDER_STAGES.map((s) => (
                  <option key={s.value} value={s.value}>
                    {s.label}
                  </option>
                ))}
              </select>
            </Card>
          )}
          <Card
            title="Linha do Tempo"
            right={<span className="text-xs text-muted-foreground">15 etapas</span>}
          >
            <ol className="space-y-2">
              {TIMELINE_STEPS.map((step) => {
                const ev = data.events.find((e) => e.label === step);
                return (
                  <li key={step} className="flex gap-2 text-sm">
                    {ev ? (
                      <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-success" />
                    ) : (
                      <Circle className="mt-0.5 size-4 shrink-0 text-border" />
                    )}
                    <div className="min-w-0 flex-1">
                      <p className={ev ? "font-bold" : "text-muted-foreground"}>{step}</p>
                      {ev ? (
                        <p className="text-xs text-muted-foreground">
                          {formatDateTime(ev.created_at)} • {ev.actor}
                        </p>
                      ) : (
                        <button
                          className="text-xs font-bold text-gold-deep hover:underline"
                          onClick={() => update({}, step, "Etapa registrada")}
                        >
                          Marcar etapa
                        </button>
                      )}
                    </div>
                  </li>
                );
              })}
            </ol>
          </Card>
        </div>
      </div>
      <div className="no-print px-6 pb-4">
        <h2 className="text-xl font-bold text-primary">Pré-visualização do Documento PDF</h2>
      </div>
      <div className="px-6 pb-10">
        <ProposalDocument p={merged} sellerName={actor} />
      </div>
    </>
  );
}

function Card({
  title,
  right,
  children,
}: {
  title: string;
  right?: React.ReactNode;
  children: React.ReactNode;
}) {
  return (
    <section className="rounded-lg border border-border bg-card p-5">
      <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-serif text-lg font-bold text-primary">{title}</h2>
        {right}
      </div>
      {children}
    </section>
  );
}
function F({
  label,
  v,
  on,
  type = "text",
}: {
  label: string;
  v: string;
  on: (v: string) => void;
  type?: string;
}) {
  return (
    <div className="space-y-1.5">
      <Label>{label}</Label>
      <Input
        type={type}
        value={v}
        step={type === "number" ? "0.01" : undefined}
        onChange={(e) => on(e.target.value)}
      />
    </div>
  );
}
function Sum({ l, v, strong }: { l: string; v: string; strong?: boolean }) {
  return (
    <div className={`rounded-md p-3 ${strong ? "bg-primary text-primary-foreground" : "bg-muted"}`}>
      <p className="text-xs opacity-80">{l}</p>
      <p className="font-mono text-lg font-bold">{v}</p>
    </div>
  );
}
function Installment({
  n,
  label,
  value,
  method,
  paidAt,
  receipt,
  onPay,
}: {
  n: 1 | 2;
  label: string;
  value: number;
  method: string | null;
  paidAt: string | null;
  receipt: string | null;
  onPay: (n: 1 | 2, m: string, r: string) => void;
}) {
  const [m, setM] = useState(method ?? "");
  const [r, setR] = useState(receipt ?? "");
  return (
    <div
      className={`rounded-md border p-4 ${paidAt ? "border-success bg-success-container/40" : "border-border"}`}
    >
      <div className="flex items-center justify-between">
        <p className="font-bold">{label}</p>
        <span className={`text-xs font-bold ${paidAt ? "text-success" : "text-warning"}`}>
          {paidAt ? "Recebido" : "Pendente"}
        </span>
      </div>
      <p className="mt-1 font-mono text-xl font-bold text-primary">{formatBRL(value)}</p>
      {paidAt ? (
        <p className="mt-2 text-xs text-muted-foreground">
          {method} • {formatDateTime(paidAt)}
          {receipt ? ` • Comprovante: ${receipt}` : ""}
        </p>
      ) : (
        <div className="mt-3 space-y-2">
          {PAYMENT_METHODS.map((pm) => (
            <label key={pm} className="flex items-center gap-2 text-sm">
              <input type="radio" name={`m${n}`} checked={m === pm} onChange={() => setM(pm)} />{" "}
              {pm}
            </label>
          ))}
          <Input
            placeholder="Nº do comprovante (opcional)"
            value={r}
            onChange={(e) => setR(e.target.value)}
          />
          <Button size="sm" className="w-full" onClick={() => onPay(n, m, r)}>
            Registrar recebimento
          </Button>
        </div>
      )}
    </div>
  );
}
