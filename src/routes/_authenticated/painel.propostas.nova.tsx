import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { allEquipmentsQuery, meQuery } from "@/lib/panel";
import { isUuid } from "@/lib/rhino-catalog-sync";
import { supabase } from "@/integrations/supabase/client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/propostas/nova")({
  component: NewProposal,
});

function NewProposal() {
  const { data: equipments = [] } = useQuery(allEquipmentsQuery());
  const { data: me } = useQuery(meQuery());
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [saving, setSaving] = useState(false);

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!me) return;
    const fd = new FormData(e.currentTarget);
    const eq = equipments.find((x) => x.id === fd.get("equipment_id"));
    const name = String(fd.get("customer_name") ?? "").trim();
    const wa = String(fd.get("whatsapp") ?? "").trim();
    if (!eq || name.length < 2 || wa.length < 10)
      return void toast.error("Preencha cliente, WhatsApp e equipamento.");
    setSaving(true);
    const { data, error } = await supabase
      .from("proposals")
      .insert({
        seller_id: me.id,
        equipment_id: isUuid(eq.id) ? eq.id : null,
        customer_name: name,
        whatsapp: wa,
        address: String(fd.get("address") ?? ""),
        equipment_name: eq.name,
        equipment_details: `${eq.brand} • Modelo ${eq.model} • Condição: ${eq.condition}${eq.warranty ? ` (${eq.warranty})` : ""}`,
        quantity: Number(fd.get("quantity") ?? 1) || 1,
      })
      .select("id")
      .single();
    if (error) {
      setSaving(false);
      return void toast.error("Não foi possível criar.");
    }
    await supabase
      .from("proposal_events")
      .insert({ proposal_id: data.id, label: "Proposta criada", actor: me.name });
    await qc.invalidateQueries({ queryKey: ["proposals"] });
    navigate({ to: "/painel/propostas/$id", params: { id: data.id } });
  }

  return (
    <>
      <PageHeader
        title="Nova Proposta"
        subtitle="Crie uma proposta direta para um cliente que chegou pelo WhatsApp ou telefone"
      />
      <form
        onSubmit={onSubmit}
        className="m-6 grid max-w-2xl gap-4 rounded-lg border border-border bg-card p-6 sm:grid-cols-2"
      >
        <div className="space-y-1.5 sm:col-span-2">
          <Label htmlFor="n-name">Cliente / Razão Social *</Label>
          <Input id="n-name" name="customer_name" required />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="n-wa">WhatsApp *</Label>
          <Input id="n-wa" name="whatsapp" required />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="n-addr">Bairro / Cidade-UF</Label>
          <Input id="n-addr" name="address" />
        </div>
        <div className="space-y-1.5 sm:col-span-2">
          <Label htmlFor="n-eq">Equipamento *</Label>
          <select
            id="n-eq"
            name="equipment_id"
            required
            className="h-9 w-full rounded-md border border-input bg-background px-3 text-sm"
          >
            <option value="">Selecione...</option>
            {equipments.map((e) => (
              <option key={e.id} value={e.id}>
                {e.name} — {e.sku}
              </option>
            ))}
          </select>
        </div>
        <div className="space-y-1.5">
          <Label htmlFor="n-qty">Quantidade</Label>
          <Input id="n-qty" name="quantity" type="number" min={1} defaultValue={1} />
        </div>
        <div className="flex items-end">
          <Button type="submit" disabled={saving} className="w-full">
            Criar e abrir editor
          </Button>
        </div>
      </form>
    </>
  );
}
