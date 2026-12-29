import { createFileRoute } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { ArrowDown, ArrowUp, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { allBannersQuery, uploadBannerImage, type Banner } from "@/lib/banners";
import { supabase } from "@/integrations/supabase/client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";

export const Route = createFileRoute("/_authenticated/painel/anuncios")({ component: BannersPage });

function BannersPage() {
  const qc = useQueryClient();
  const { data = [] } = useQuery(allBannersQuery());
  const refresh = () => qc.invalidateQueries({ queryKey: ["banners"] });

  async function add() {
    const position = (data.at(-1)?.position ?? 0) + 1;
    const { error } = await supabase
      .from("banners")
      .insert({ title: "Novo anúncio", position, active: false });
    if (error) return void toast.error("Não foi possível criar o anúncio.");
    refresh();
  }
  async function swap(a: Banner, b: Banner | undefined) {
    if (!b) return;
    await supabase.from("banners").update({ position: b.position }).eq("id", a.id);
    await supabase.from("banners").update({ position: a.position }).eq("id", b.id);
    refresh();
  }

  return (
    <div>
      <PageHeader
        title="Anúncios da Home"
        subtitle="Banners rotativos exibidos no topo da loja virtual."
      />
      <Button onClick={add} className="mb-4">
        <Plus className="size-4" /> Novo anúncio
      </Button>
      <div className="space-y-4">
        {data.map((b, i) => (
          <BannerRow
            key={b.id}
            b={b}
            onUp={() => swap(b, data[i - 1])}
            onDown={() => swap(b, data[i + 1])}
            onChange={refresh}
          />
        ))}
      </div>
    </div>
  );
}

function BannerRow({
  b,
  onUp,
  onDown,
  onChange,
}: {
  b: Banner;
  onUp: () => void;
  onDown: () => void;
  onChange: () => void;
}) {
  const [busy, setBusy] = useState(false);
  async function save(patch: Partial<Banner>) {
    const { error } = await supabase.from("banners").update(patch).eq("id", b.id);
    if (error) return void toast.error("Não foi possível salvar.");
    toast.success("Anúncio salvo");
    onChange();
  }
  async function upload(file: File | undefined) {
    if (!file) return;
    setBusy(true);
    try {
      await save({ image_url: await uploadBannerImage(file) });
    } catch (e) {
      toast.error(e instanceof Error ? e.message : "Falha no envio.");
    } finally {
      setBusy(false);
    }
  }
  async function remove() {
    if (!confirm("Excluir este anúncio?")) return;
    await supabase.from("banners").delete().eq("id", b.id);
    onChange();
  }

  return (
    <form
      className="grid gap-4 rounded-lg border border-border bg-card p-4 md:grid-cols-[200px_minmax(0,1fr)]"
      onSubmit={(e) => {
        e.preventDefault();
        const f = new FormData(e.currentTarget);
        const sku = String(f.get("link_sku") ?? "").trim();
        void save({
          title: String(f.get("title")).trim() || "Anúncio",
          subtitle: String(f.get("subtitle")).trim(),
          cta_label: String(f.get("cta_label")).trim() || "Solicitar proposta",
          link_sku: sku || null,
        });
      }}
    >
      <div className="space-y-2">
        {b.image_url ? (
          <img src={b.image_url} alt="" className="aspect-video w-full rounded object-cover" />
        ) : (
          <div className="aspect-video w-full rounded bg-muted" />
        )}
        <Label htmlFor={`img-${b.id}`}>Imagem do banner</Label>
        <Input
          id={`img-${b.id}`}
          type="file"
          accept="image/*"
          disabled={busy}
          onChange={(e) => upload(e.target.files?.[0])}
        />
        <p className="text-xs text-muted-foreground">
          {busy ? "Enviando..." : "JPG, PNG ou WEBP até 5 MB"}
        </p>
      </div>
      <div className="grid gap-3 sm:grid-cols-2">
        <div className="space-y-1.5 sm:col-span-2">
          <Label htmlFor={`t-${b.id}`}>Título</Label>
          <Input id={`t-${b.id}`} name="title" defaultValue={b.title} maxLength={90} />
        </div>
        <div className="space-y-1.5 sm:col-span-2">
          <Label htmlFor={`s-${b.id}`}>Texto</Label>
          <Input id={`s-${b.id}`} name="subtitle" defaultValue={b.subtitle} maxLength={160} />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor={`c-${b.id}`}>Texto do botão</Label>
          <Input id={`c-${b.id}`} name="cta_label" defaultValue={b.cta_label} maxLength={30} />
        </div>
        <div className="space-y-1.5">
          <Label htmlFor={`k-${b.id}`}>SKU do equipamento (opcional)</Label>
          <Input
            id={`k-${b.id}`}
            name="link_sku"
            defaultValue={b.link_sku ?? ""}
            className="font-mono"
          />
        </div>
        <div className="flex flex-wrap items-center gap-3 sm:col-span-2">
          <label className="flex items-center gap-2 text-sm">
            <Switch checked={b.active} onCheckedChange={(v) => save({ active: v })} />{" "}
            {b.active ? "Ativo na loja" : "Oculto"}
          </label>
          <Button type="button" variant="outline" size="icon" aria-label="Subir" onClick={onUp}>
            <ArrowUp className="size-4" />
          </Button>
          <Button type="button" variant="outline" size="icon" aria-label="Descer" onClick={onDown}>
            <ArrowDown className="size-4" />
          </Button>
          <Button type="submit" className="ml-auto">
            Salvar
          </Button>
          <Button
            type="button"
            variant="ghost"
            size="icon"
            aria-label="Excluir anúncio"
            onClick={remove}
          >
            <Trash2 className="size-4 text-destructive" />
          </Button>
        </div>
      </div>
    </form>
  );
}
