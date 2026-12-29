import logo from "@/assets/claumaq-logo.png.asset.json";
import {
  COMPANY,
  formatBRL,
  formatDate,
  orderCode,
  proposalCode,
  splitInstallments,
} from "@/lib/claumaq";
import type { Proposal } from "@/lib/panel";

export function ProposalDocument({ p, sellerName }: { p: Proposal; sellerName: string }) {
  const isOrder = p.status === "aprovada";
  const s = splitInstallments(p.quantity, Number(p.unit_price));
  return (
    <div className="print-sheet mx-auto w-full max-w-[210mm] bg-card p-8 text-[13px] text-foreground shadow-card">
      <div className="flex items-start justify-between gap-4 border-b-4 border-gold pb-4">
        <div className="flex items-center gap-3">
          <img src={logo.url} alt="CLAUMAQ" className="h-20 w-auto mix-blend-multiply" />
          <div>
            <p className="font-serif text-xl font-bold text-primary">CLAUMAQ EQUIPAMENTOS</p>
            <p className="text-xs">
              {COMPANY.city} • CNPJ: {COMPANY.cnpj}
            </p>
            <p className="text-xs">
              Tel: {COMPANY.phone} • WhatsApp: {COMPANY.whatsapp}
            </p>
          </div>
        </div>
        <div className="text-right">
          <p className="font-serif text-lg font-bold text-primary">
            {isOrder ? "Pedido Comercial" : "Proposta Comercial"}
          </p>
          <p className="font-mono text-sm font-bold">
            Nº {isOrder ? orderCode(p.order_number) : proposalCode(p.number)}
          </p>
          <p className="text-xs">DATA: {formatDate(p.created_at)}</p>
          {!isOrder && (
            <p className="text-xs font-bold text-gold-deep">
              Validade: {formatDate(p.valid_until)}
            </p>
          )}
        </div>
      </div>
      <div className="mt-4 grid grid-cols-2 gap-3 rounded border border-border p-3">
        <Field l="Cliente / Razão Social" v={p.customer_name} />
        <Field l="WhatsApp / Telefone" v={p.whatsapp} />
        <Field l="Endereço / Bairro / Cidade-UF" v={p.address || "A informar"} />
        <Field l="CEP / CNPJ-CPF" v={`${p.cep || "A informar"} • ${p.document || "A informar"}`} />
      </div>
      <table className="mt-4 w-full border border-border">
        <thead className="bg-primary text-left text-xs text-primary-foreground">
          <tr>
            <th className="p-2">Qtde.</th>
            <th className="p-2">Unid.</th>
            <th className="p-2">Descrição do Equipamento / Especificações</th>
            <th className="p-2 text-right">V. Unitário</th>
            <th className="p-2 text-right">Total</th>
          </tr>
        </thead>
        <tbody>
          <tr className="align-top">
            <td className="p-2">{p.quantity}</td>
            <td className="p-2">pç</td>
            <td className="p-2">
              <p className="font-bold">{p.equipment_name}</p>
              <p className="text-xs text-muted-foreground">{p.equipment_details}</p>
            </td>
            <td className="p-2 text-right font-mono">{formatBRL(p.unit_price)}</td>
            <td className="p-2 text-right font-mono font-bold">{formatBRL(s.total)}</td>
          </tr>
        </tbody>
      </table>
      <div className="mt-4 grid grid-cols-2 gap-3">
        <div className="rounded border border-border p-3">
          <p className="font-bold text-primary">Condição de Pagamento dos Equipamentos</p>
          <p className="mt-1">
            1ª Parcela (50% confirmação do pedido): <b>{formatBRL(s.first)}</b>
          </p>
          <p>
            2ª Parcela (50% na entrega): <b>{formatBRL(s.second)}</b>
          </p>
          <p className="mt-1 text-xs text-muted-foreground">
            Formas aceitas: PIX (CNPJ {COMPANY.cnpj}), Cartão de Crédito ou Débito.
          </p>
        </div>
        <div className="rounded border border-gold bg-gold-container/40 p-3">
          <p className="font-bold text-primary">Transporte (Separado) • Pgto: COMPRADOR</p>
          <p className="mt-1">
            Transportadora: {p.carrier || "A definir"}
            {p.freight_mode ? ` / ${p.freight_mode}` : ""}
          </p>
          {p.freight_deadline && <p>Prazo: {p.freight_deadline}</p>}
          <p>
            Frete negociado à parte: <b>{formatBRL(p.freight_value)}</b>
          </p>
        </div>
      </div>
      <div className="mt-4 flex justify-end rounded bg-primary px-4 py-3 text-primary-foreground">
        <span className="mr-6 font-bold">Total Equipamentos</span>
        <span className="font-mono text-lg font-bold">{formatBRL(s.total)}</span>
      </div>
      <div className="mt-16 grid grid-cols-2 gap-10 text-center text-xs">
        <div className="border-t border-foreground pt-2">
          <b>{sellerName}</b>
          <br />
          Assinatura Vendedor • CLAUMAQ
        </div>
        <div className="border-t border-foreground pt-2">
          <b>{p.customer_name}</b>
          <br />
          Assinatura Comprador
        </div>
      </div>
    </div>
  );
}

function Field({ l, v }: { l: string; v: string }) {
  return (
    <div>
      <p className="text-[10px] font-bold uppercase tracking-wide text-muted-foreground">{l}</p>
      <p className="font-bold">{v}</p>
    </div>
  );
}
