import { useState } from "react";
import { z } from "zod";
import { CheckCircle2, MessageCircle } from "lucide-react";
import { toast } from "sonner";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { supabase } from "@/integrations/supabase/client";
import { companyWhatsappLink } from "@/lib/claumaq";
import type { Equipment } from "@/lib/equipments";
import { isUuid } from "@/lib/rhino-catalog-sync";

const schema = z.object({
  customer_name: z.string().trim().min(2, "Informe seu nome").max(120),
  whatsapp: z
    .string()
    .trim()
    .regex(/^[\d\s()+-]{10,20}$/, "WhatsApp com DDD"),
  quantity: z.coerce.number().int().min(1).max(999),
  cep: z.string().trim().max(10),
  city: z.string().trim().max(80),
  uf: z.string().trim().max(2),
});

export function QuoteDialog({
  equipment,
  open,
  onOpenChange,
}: {
  equipment: Equipment | null;
  open: boolean;
  onOpenChange: (o: boolean) => void;
}) {
  const [sending, setSending] = useState(false);
  const [done, setDone] = useState(false);

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!equipment) return;
    const fd = Object.fromEntries(new FormData(e.currentTarget));
    const parsed = schema.safeParse(fd);
    if (!parsed.success) {
      toast.error(parsed.error.issues[0]?.message ?? "Confira os dados");
      return;
    }
    setSending(true);
    const v = parsed.data;
    const { error } = await supabase.from("quote_requests").insert({
      equipment_id: isUuid(equipment.id) ? equipment.id : null,
      equipment_name: `${equipment.name} (${equipment.model})`,
      customer_name: v.customer_name,
      whatsapp: v.whatsapp,
      quantity: v.quantity,
      cep: v.cep || null,
      city: v.city || null,
      uf: v.uf.toUpperCase() || null,
    });
    setSending(false);
    if (error) {
      toast.error("Não foi possível enviar agora. Tente novamente.");
      return;
    }
    setDone(true);
    const msg = `Olá! Gostaria de uma proposta para:\n*${equipment.name}* (${equipment.brand} ${equipment.model} • SKU ${equipment.sku})\nQuantidade: ${v.quantity}\nNome: ${v.customer_name}\nCidade: ${v.city}${v.uf ? `/${v.uf.toUpperCase()}` : ""} • CEP ${v.cep}`;
    window.open(companyWhatsappLink(msg), "_blank", "noopener");
  }

  return (
    <Dialog
      open={open}
      onOpenChange={(o) => {
        onOpenChange(o);
        if (!o) setDone(false);
      }}
    >
      <DialogContent className="sm:max-w-md">
        {done ? (
          <div className="py-6 text-center">
            <CheckCircle2 className="mx-auto size-14 text-success" />
            <DialogTitle className="mt-4 font-serif text-2xl">Solicitação enviada!</DialogTitle>
            <DialogDescription className="mt-2">
              Nosso vendedor recebeu seu pedido e responderá no seu WhatsApp.
            </DialogDescription>
            <Button className="mt-6" onClick={() => onOpenChange(false)}>
              Fechar
            </Button>
          </div>
        ) : (
          <>
            <DialogHeader>
              <DialogTitle className="font-serif text-2xl">
                Solicitar Proposta pelo WhatsApp
              </DialogTitle>
              <DialogDescription>
                Sem cadastro e sem senha. O vendedor responde com a proposta em PDF.
              </DialogDescription>
            </DialogHeader>
            <div className="rounded-md bg-muted p-3 text-sm">
              <p className="text-xs font-bold uppercase tracking-wide text-muted-foreground">
                Equipamento
              </p>
              <p className="font-bold text-primary">
                {equipment?.name} ({equipment?.model})
              </p>
            </div>
            <form onSubmit={onSubmit} className="grid grid-cols-6 gap-3">
              <div className="col-span-6 space-y-1.5">
                <Label htmlFor="q-name">Nome completo *</Label>
                <Input id="q-name" name="customer_name" required maxLength={120} />
              </div>
              <div className="col-span-4 space-y-1.5">
                <Label htmlFor="q-wa">WhatsApp com DDD *</Label>
                <Input
                  id="q-wa"
                  name="whatsapp"
                  required
                  inputMode="tel"
                  placeholder="(11) 90000-0000"
                  maxLength={20}
                />
              </div>
              <div className="col-span-2 space-y-1.5">
                <Label htmlFor="q-qty">Qtd. *</Label>
                <Input
                  id="q-qty"
                  name="quantity"
                  type="number"
                  min={1}
                  max={999}
                  defaultValue={1}
                  required
                />
              </div>
              <div className="col-span-2 space-y-1.5">
                <Label htmlFor="q-cep">CEP</Label>
                <Input id="q-cep" name="cep" maxLength={10} />
              </div>
              <div className="col-span-3 space-y-1.5">
                <Label htmlFor="q-city">Cidade</Label>
                <Input id="q-city" name="city" maxLength={80} />
              </div>
              <div className="col-span-1 space-y-1.5">
                <Label htmlFor="q-uf">UF</Label>
                <Input id="q-uf" name="uf" maxLength={2} />
              </div>
              <Button
                type="submit"
                disabled={sending}
                className="col-span-6 mt-2 h-11 bg-whatsapp font-bold text-whatsapp-foreground hover:bg-whatsapp/90"
              >
                <MessageCircle /> {sending ? "Enviando..." : "Enviar para o WhatsApp"}
              </Button>
            </form>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
