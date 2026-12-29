import { useState } from "react";
import { FileText, Mail, MessageCircle, Upload } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import type { Proposal } from "@/lib/panel";
import type { TablesUpdate } from "@/integrations/supabase/types";
import { formatDate, orderCode, whatsappLink } from "@/lib/claumaq";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { validateInvoiceFile } from "@/lib/invoices";

const TEN_YEARS = 60 * 60 * 24 * 365 * 10;

async function uploadInvoiceFile(proposalId: string, file: File, kind: "pdf" | "xml") {
  const path = `${proposalId}/${Date.now()}-nota.${kind}`;
  const up = await supabase.storage
    .from("invoices")
    .upload(path, file, { contentType: kind === "pdf" ? "application/pdf" : "application/xml" });
  if (up.error) throw up.error;
  const { data, error } = await supabase.storage.from("invoices").createSignedUrl(path, TEN_YEARS);
  if (error) throw error;
  return data.signedUrl;
}

export function InvoiceCard({
  p,
  onUpdate,
}: {
  p: Proposal;
  onUpdate: (patch: TablesUpdate<"proposals">, event?: string, ok?: string) => Promise<void>;
}) {
  const [num, setNum] = useState(p.invoice_number ?? "");
  const [pdf, setPdf] = useState<File | null>(null);
  const [xml, setXml] = useState<File | null>(null);
  const [email, setEmail] = useState("");
  const [busy, setBusy] = useState(false);

  async function save() {
    if (!num.trim()) return void toast.error("Informe o número da nota.");
    if (!pdf && !p.invoice_pdf_url) return void toast.error("Anexe o PDF (DANFE) da nota.");
    setBusy(true);
    try {
      if (pdf) await validateInvoiceFile(pdf, "pdf");
      if (xml) await validateInvoiceFile(xml, "xml");
      const patch: TablesUpdate<"proposals"> = {
        invoice_number: num.trim(),
        invoice_issued_at: p.invoice_issued_at ?? new Date().toISOString(),
      };
      if (pdf) patch.invoice_pdf_url = await uploadInvoiceFile(p.id, pdf, "pdf");
      if (xml) patch.invoice_xml_url = await uploadInvoiceFile(p.id, xml, "xml");
      await onUpdate(
        patch,
        p.invoice_number ? undefined : "Nota fiscal anexada",
        "Nota fiscal salva",
      );
      setPdf(null);
      setXml(null);
    } catch (error) {
      toast.error(
        error instanceof Error ? error.message : "Não foi possível salvar a nota fiscal.",
      );
    } finally {
      setBusy(false);
    }
  }

  const text = () =>
    `Olá ${p.customer_name}! Segue a Nota Fiscal Eletrônica nº ${p.invoice_number} referente ao pedido ${orderCode(p.order_number)} da CLAUMAQ Equipamentos.\n\nDANFE (PDF): ${p.invoice_pdf_url}${p.invoice_xml_url ? `\nXML: ${p.invoice_xml_url}` : ""}`;

  function sendWhatsapp() {
    window.open(whatsappLink(p.whatsapp, text()), "_blank", "noopener");
  }
  function sendEmail() {
    if (!/^\S+@\S+\.\S+$/.test(email)) return void toast.error("Informe um e-mail válido.");
    const subject = `Nota Fiscal nº ${p.invoice_number} - CLAUMAQ Equipamentos`;
    window.location.href = `mailto:${email}?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(text())}`;
  }

  return (
    <section className="rounded-lg border border-border bg-card p-5">
      <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-serif text-lg font-bold text-primary">
          4. Nota Fiscal Eletrônica (NF-e)
        </h2>
        {p.invoice_number && (
          <span className="rounded bg-success-container px-2 py-0.5 text-xs font-bold text-success">
            NF-e nº {p.invoice_number} • {formatDate(p.invoice_issued_at)}
          </span>
        )}
      </div>
      <p className="mb-4 text-sm text-muted-foreground">
        Emita a nota no Emissor do Sebrae/SEFAZ, depois anexe aqui o PDF (DANFE) e o XML para enviar
        ao comprador.
      </p>
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="space-y-1.5">
          <Label htmlFor="nf-num">Número da NF-e</Label>
          <Input
            id="nf-num"
            value={num}
            onChange={(e) => setNum(e.target.value)}
            placeholder="Ex.: 000123"
          />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="nf-pdf">PDF (DANFE)</Label>
          <Input
            id="nf-pdf"
            type="file"
            accept="application/pdf"
            onChange={(e) => setPdf(e.target.files?.[0] ?? null)}
          />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="nf-xml">XML (opcional)</Label>
          <Input
            id="nf-xml"
            type="file"
            accept=".xml,application/xml,text/xml"
            onChange={(e) => setXml(e.target.files?.[0] ?? null)}
          />
        </div>
      </div>
      <div className="mt-3 flex flex-wrap gap-2">
        <Button onClick={save} disabled={busy}>
          <Upload /> {busy ? "Enviando..." : "Salvar nota fiscal"}
        </Button>
        {p.invoice_pdf_url && (
          <Button variant="outline" asChild>
            <a href={p.invoice_pdf_url} target="_blank" rel="noopener">
              <FileText /> Ver DANFE
            </a>
          </Button>
        )}
        {p.invoice_xml_url && (
          <Button variant="outline" asChild>
            <a href={p.invoice_xml_url} target="_blank" rel="noopener">
              <FileText /> Ver XML
            </a>
          </Button>
        )}
      </div>
      {p.invoice_pdf_url && p.invoice_number && (
        <div className="mt-5 grid gap-3 border-t border-border pt-4 sm:grid-cols-[auto_minmax(0,1fr)_auto] sm:items-end">
          <Button
            className="bg-whatsapp text-whatsapp-foreground hover:bg-whatsapp/90"
            onClick={sendWhatsapp}
          >
            <MessageCircle /> Abrir WhatsApp
          </Button>
          <div className="space-y-1.5">
            <Label htmlFor="nf-email">E-mail do comprador</Label>
            <Input
              id="nf-email"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="comprador@empresa.com.br"
            />
          </div>
          <Button variant="outline" onClick={sendEmail}>
            <Mail /> Abrir e-mail
          </Button>
        </div>
      )}
    </section>
  );
}
