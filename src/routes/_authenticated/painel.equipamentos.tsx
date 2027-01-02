import { subcategoryOf } from "@/lib/subcategories";
import { createFileRoute } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useMemo, useState } from "react";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { z } from "zod";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { PdfCatalogImporter } from "@/components/claumaq/PdfCatalogImporter";
import { allEquipmentsQuery } from "@/lib/panel";
import { addCategory, categoriesQuery, normalizeCategoryName } from "@/lib/categories";
import type { CatalogPdfProduct } from "@/lib/catalog-pdf";
import type { Equipment } from "@/lib/equipments";
import { uploadEquipmentPhoto } from "@/lib/equipment-photos";
import { isUuid } from "@/lib/rhino-catalog-sync";
import { supabase } from "@/integrations/supabase/client";
import { CONDITIONS } from "@/lib/claumaq";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";

export const Route = createFileRoute("/_authenticated/painel/equipamentos")({
  component: EquipmentsPage,
});

const schema = z.object({
  name: z.string().trim().min(2, "Nome obrigatório").max(150),
  sku: z.string().trim().min(2, "SKU obrigatório").max(40),
  category: z.string().min(1, "Escolha ou crie uma categoria"),
  subcategory: z.string().trim().max(60),
  brand: z.string().trim().max(60),
  model: z.string().trim().max(60),
  condition: z.string().min(1),
  tag: z.string().max(30),
  dimensions: z.string().trim().max(80),
  spec: z.string().trim().max(150),
  warranty: z.string().trim().max(60),
  stock: z.coerce.number().int().min(0).max(9999),
  image_url: z.string().trim().max(500),
  description: z.string().trim().max(2000),
});

function EquipmentsPage() {
  const { data = [] } = useQuery(allEquipmentsQuery());
  const { data: categories = [] } = useQuery(categoriesQuery());
  const qc = useQueryClient();
  const [editing, setEditing] = useState<Equipment | null>(null);
  const [draft, setDraft] = useState<CatalogPdfProduct | null>(null);
  const [formKey, setFormKey] = useState(0);
  const names = useMemo(() => categories.map((c) => c.name), [categories]);
  const existingSkus = useMemo(() => new Set(data.map((e) => e.sku.toUpperCase())), [data]);

  const refresh = () => {
    qc.invalidateQueries({ queryKey: ["equipments"] });
    qc.invalidateQueries({ queryKey: ["categories"] });
  };

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const parsed = schema.safeParse(Object.fromEntries(new FormData(e.currentTarget)));
    if (!parsed.success)
      return void toast.error(parsed.error.issues[0]?.message ?? "Confira os campos");
    const catName = normalizeCategoryName(parsed.data.category);
    if (catName && !names.some((n) => n.toLowerCase() === catName.toLowerCase())) {
      await addCategory(catName);
    }
    const v = {
      ...parsed.data,
      category: catName || parsed.data.category,
      tag: parsed.data.tag || null,
      warranty: parsed.data.warranty || null,
      image_url: parsed.data.image_url || null,
      sku: parsed.data.sku.toUpperCase(),
    };
    const { error } =
      editing && isUuid(editing.id)
        ? await supabase.from("equipments").update(v).eq("id", editing.id)
        : await supabase.from("equipments").insert(v);
    if (error)
      return void toast.error(
        error.code === "23505"
          ? "Já existe um equipamento com esse SKU."
          : "Não foi possível salvar.",
      );
    toast.success(editing ? "Equipamento atualizado" : "Equipamento cadastrado na loja");
    if (!editing)
      window.__lovableEvents?.track?.("project.equipment_created", {
        has_photo: !!v.image_url,
        category: v.category,
      });
    setEditing(null);
    setDraft(null);
    setFormKey((k) => k + 1);
    refresh();
  }

  async function toggle(e: Equipment) {
    if (!isUuid(e.id)) {
      await supabase.from("equipments").insert({
        sku: e.sku,
        name: e.name,
        category: e.category,
        subcategory: e.subcategory ?? "",
        brand: e.brand,
        model: e.model,
        condition: e.condition,
        tag: e.tag,
        dimensions: e.dimensions,
        spec: e.spec,
        description: e.description,
        warranty: e.warranty,
        stock: e.stock,
        image_url: e.image_url,
        active: !e.active,
      });
    } else {
      await supabase.from("equipments").update({ active: !e.active }).eq("id", e.id);
    }
    refresh();
  }
  async function remove(e: Equipment) {
    if (!confirm(`Excluir ${e.name}?`)) return;
    if (!isUuid(e.id)) {
      toast.info("Sincronize o catálogo antes de excluir este item.");
      return;
    }
    const { error } = await supabase.from("equipments").delete().eq("id", e.id);
    if (error) return void toast.error("Não foi possível excluir.");
    refresh();
  }

  function applyPdfDraft(product: CatalogPdfProduct) {
    setEditing(null);
    setDraft(product);
    setFormKey((k) => k + 1);
    toast.success(`"${product.name}" carregado no formulário`);
  }

  const ed = editing;
  const source = ed ?? draft;
  return (
    <>
      <PageHeader
        title="Cadastro de Equipamentos"
        subtitle="Adicione novos itens, importe produtos de catálogos em PDF ou gerencie máquinas revisadas"
        actions={
          <PdfCatalogImporter
            siteCategories={names}
            existingSkus={existingSkus}
            onApplyToForm={applyPdfDraft}
          />
        }
      />
      <div className="grid gap-6 p-6 xl:grid-cols-[420px_minmax(0,1fr)]">
        <form
          key={`${formKey}-${ed?.id ?? draft?.sku ?? "new"}`}
          onSubmit={onSubmit}
          className="grid h-fit grid-cols-2 gap-3 rounded-lg border border-border bg-card p-5"
        >
          <div className="col-span-2 flex items-center justify-between gap-2">
            <p className="font-serif text-lg font-bold text-primary">
              {ed
                ? "Editar equipamento"
                : draft
                  ? "Novo equipamento (do catálogo PDF)"
                  : "Novo equipamento"}
            </p>
            {draft && !ed && (
              <button
                type="button"
                onClick={() => {
                  setDraft(null);
                  setFormKey((k) => k + 1);
                }}
                className="text-xs font-bold text-muted-foreground hover:text-primary"
              >
                Limpar rascunho
              </button>
            )}
          </div>
          <Fld c="col-span-2" l="Nome do equipamento *" n="name" d={source?.name} />
          <Fld l="Código interno (SKU) *" n="sku" d={source?.sku} />
          <CategoryField current={source?.category} names={names} />
          <Fld
            c="col-span-2"
            l="Subcategoria (em branco = automática pelo nome)"
            n="subcategory"
            d={ed?.subcategory ?? ""}
          />
          <Fld l="Marca" n="brand" d={source?.brand} />
          <Fld l="Modelo" n="model" d={source?.model} />
          <Sel l="Condição *" n="condition" d={source?.condition} o={CONDITIONS} />
          <Sel l="Selo" n="tag" d={ed?.tag ?? ""} o={["", "Destaque", "Lançamento", "Oferta"]} />
          <Fld l="Dimensões (L x P x A)" n="dimensions" d={source?.dimensions} />
          <Fld l="Garantia" n="warranty" d={source?.warranty ?? ""} />
          <Fld c="col-span-2" l="Especificação curta" n="spec" d={source?.spec} />
          <Fld l="Estoque" n="stock" d={String(source?.stock ?? 1)} t="number" />
          <PhotoField current={source?.image_url ?? ""} />
          <div className="col-span-2 space-y-1.5">
            <Label htmlFor="f-desc">Descrição técnica</Label>
            <Textarea id="f-desc" name="description" rows={4} defaultValue={source?.description} />
          </div>
          <div className="col-span-2 flex gap-2">
            <Button type="submit" className="flex-1">
              <Plus /> {ed ? "Salvar" : "Cadastrar na loja"}
            </Button>
            {ed && (
              <Button type="button" variant="outline" onClick={() => setEditing(null)}>
                Cancelar
              </Button>
            )}
          </div>
        </form>
        <div className="overflow-x-auto rounded-lg border border-border bg-card">
          <table className="w-full text-sm">
            <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
              <tr>
                <th className="px-4 py-3">Equipamento</th>
                <th className="px-4 py-3">Categoria</th>
                <th className="px-4 py-3">Estoque</th>
                <th className="px-4 py-3">Na loja</th>
                <th className="px-4 py-3" />
              </tr>
            </thead>
            <tbody>
              {data.map((e) => (
                <tr key={e.id} className="border-t border-border">
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-3">
                      {e.image_url && (
                        <img
                          src={e.image_url}
                          alt=""
                          className="size-12 shrink-0 rounded border border-border bg-white object-contain p-0.5"
                          loading="lazy"
                        />
                      )}
                      <div className="min-w-0">
                        <p className="font-bold">{e.name}</p>
                        <p className="font-mono text-xs text-muted-foreground">
                          {e.sku} • {e.condition}
                        </p>
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3">
                    {e.category}
                    <span className="block text-xs text-muted-foreground">{subcategoryOf(e)}</span>
                  </td>
                  <td className="px-4 py-3">{e.stock}</td>
                  <td className="px-4 py-3">
                    <Switch
                      checked={e.active}
                      onCheckedChange={() => toggle(e)}
                      aria-label="Exibir na loja"
                    />
                  </td>
                  <td className="px-4 py-3 text-right">
                    <Button
                      size="icon"
                      variant="ghost"
                      onClick={() => {
                        setDraft(null);
                        setEditing(e);
                      }}
                      aria-label="Editar"
                    >
                      <Pencil />
                    </Button>
                    <Button
                      size="icon"
                      variant="ghost"
                      onClick={() => remove(e)}
                      aria-label="Excluir"
                    >
                      <Trash2 />
                    </Button>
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

/** Category select plus an inline field to create a new one without leaving the form. */
function CategoryField({ current, names }: { current?: string | undefined; names: string[] }) {
  const qc = useQueryClient();
  const [value, setValue] = useState(current || names[0] || "");
  const [newName, setNewName] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (current) {
      setValue(current);
    } else if (names[0]) {
      setValue((prev) => prev || names[0] || "");
    }
  }, [current, names]);

  async function create() {
    const name = normalizeCategoryName(newName);
    if (!name) return void toast.error("Informe o nome da categoria.");
    setBusy(true);
    const res = await addCategory(name);
    if (!res.ok) {
      setBusy(false);
      return void toast.error(res.message);
    }
    await qc.refetchQueries({ queryKey: ["categories"] });
    setBusy(false);
    setNewName("");
    setValue(res.name);
    toast.success(`Categoria "${res.name}" criada`);
  }

  return (
    <>
      <div className="space-y-1.5">
        <Label htmlFor="f-category">Categoria *</Label>
        <select
          id="f-category"
          name="category"
          value={value}
          onChange={(e) => setValue(e.target.value)}
          className="h-9 w-full rounded-md border border-input bg-background px-3 text-sm"
        >
          {!names.includes(value) && value && <option value={value}>{value} (nova)</option>}
          {names.map((x) => (
            <option key={x} value={x}>
              {x}
            </option>
          ))}
        </select>
      </div>
      <div className="space-y-1.5">
        <Label htmlFor="f-new-category">Nova categoria</Label>
        <div className="flex gap-2">
          <Input
            id="f-new-category"
            value={newName}
            onChange={(e) => setNewName(e.target.value)}
            placeholder="Ex.: Frios"
            maxLength={40}
          />
          <Button
            type="button"
            variant="outline"
            size="icon"
            onClick={create}
            disabled={busy}
            aria-label="Criar categoria"
          >
            <Plus />
          </Button>
        </div>
      </div>
    </>
  );
}

/** Uploads the photo to storage and keeps a long-lived link in the hidden image_url field. */
function PhotoField({ current }: { current: string }) {
  const [url, setUrl] = useState(current);
  const [busy, setBusy] = useState(false);

  async function upload(file: File | undefined) {
    if (!file) return;
    if (!file.type.startsWith("image/")) return void toast.error("Escolha um arquivo de imagem.");
    if (file.size > 5 * 1024 * 1024) return void toast.error("A foto deve ter até 5 MB.");
    setBusy(true);
    let signedUrl: string;
    try {
      signedUrl = await uploadEquipmentPhoto(file);
    } catch (err) {
      return void toast.error(err instanceof Error ? err.message : "Não foi possível enviar.");
    } finally {
      setBusy(false);
    }
    const replaced = !!url;
    setUrl(signedUrl);
    toast.success("Foto enviada");
    window.__lovableEvents?.track?.("project.equipment_photo_uploaded", {
      replaced,
      size_kb: Math.round(file.size / 1024),
    });
    if (replaced) window.__lovableEvents?.track?.("project.equipment_photo_replaced", {});
  }

  return (
    <div className="col-span-2 space-y-1.5">
      <Label htmlFor="f-photo">Foto do equipamento</Label>
      <input type="hidden" name="image_url" value={url} />
      <div className="flex items-center gap-3">
        {url ? (
          <img
            src={url}
            alt="Prévia da foto"
            className="size-16 shrink-0 rounded border border-border bg-white object-contain p-0.5"
          />
        ) : (
          <div className="size-16 shrink-0 rounded bg-muted" />
        )}
        <div className="min-w-0 flex-1 space-y-1">
          <Input
            id="f-photo"
            type="file"
            accept="image/*"
            disabled={busy}
            onChange={(e) => upload(e.target.files?.[0])}
          />
          <p className="text-xs text-muted-foreground">
            {busy ? "Enviando..." : "JPG, PNG ou WEBP até 5 MB"}
          </p>
          {url && (
            <button
              type="button"
              className="text-xs text-destructive underline"
              onClick={() => setUrl("")}
            >
              Remover foto
            </button>
          )}
        </div>
      </div>
    </div>
  );
}

function Fld({
  l,
  n,
  d,
  t = "text",
  c = "",
}: {
  l: string;
  n: string;
  d?: string | undefined;
  t?: string;
  c?: string;
}) {
  return (
    <div className={`space-y-1.5 ${c}`}>
      <Label htmlFor={`f-${n}`}>{l}</Label>
      <Input id={`f-${n}`} name={n} type={t} defaultValue={d} />
    </div>
  );
}
function Sel({
  l,
  n,
  d,
  o,
}: {
  l: string;
  n: string;
  d?: string | undefined;
  o: readonly string[];
}) {
  return (
    <div className="space-y-1.5">
      <Label htmlFor={`f-${n}`}>{l}</Label>
      <select
        id={`f-${n}`}
        name={n}
        defaultValue={d ?? o[0]}
        className="h-9 w-full rounded-md border border-input bg-background px-3 text-sm"
      >
        {o.map((x) => (
          <option key={x} value={x}>
            {x || "Nenhum"}
          </option>
        ))}
      </select>
    </div>
  );
}
