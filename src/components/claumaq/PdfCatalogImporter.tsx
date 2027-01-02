import { useMemo, useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import {
  CheckCircle2,
  ExternalLink,
  FileText,
  FileUp,
  Loader2,
  Plus,
  Sparkles,
  Tags,
} from "lucide-react";
import { toast } from "sonner";
import {
  ATTACHED_REFRIRANGEL_CATALOG,
  ATTACHED_RHINO_CATALOG,
  ATTACHED_SUPRITECS_CATALOG,
  ATTACHED_COPAMETAL_CATALOG,
  ATTACHED_FRILUX_CATALOG,
  ATTACHED_UPX_CATALOG,
  type CatalogPdfExtractionResult,
  type CatalogPdfProduct,
} from "@/lib/catalog-pdf";
import { REFRIRANGEL_CATALOG_PRODUCTS } from "@/lib/refrirangel-catalog-seed";
import { RHINO_CATALOG_PRODUCTS } from "@/lib/rhino-catalog-seed";
import { SUPRITECS_CATALOG_PRODUCTS } from "@/lib/supritecs-catalog-seed";
import { COPAMETAL_CATALOG_PRODUCTS } from "@/lib/copametal-catalog-seed";
import { FRILUX_CATALOG_PRODUCTS } from "@/lib/frilux-catalog-seed";
import { UPX_CATALOG_PRODUCTS } from "@/lib/upx-catalog-seed";
import { extractCatalogPdfFn } from "@/lib/catalog-pdf.functions";
import { addCategory, normalizeCategoryName } from "@/lib/categories";
import { draftFromImage, draftsFromPdf, type LocalDraft } from "@/lib/catalog-local";
import { uploadEquipmentPhoto } from "@/lib/equipment-photos";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";

type DraftRow = CatalogPdfProduct & {
  _rowId: string;
  selected: boolean;
  photo?: File | null;
  preview?: string;
};

interface PdfCatalogImporterProps {
  siteCategories: string[];
  existingSkus: Set<string>;
  onApplyToForm: (product: CatalogPdfProduct) => void;
}

function fileToBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const res = typeof reader.result === "string" ? reader.result : "";
      const idx = res.indexOf(",");
      resolve(idx >= 0 ? res.slice(idx + 1) : res);
    };
    reader.onerror = () => reject(new Error("Não foi possível ler o arquivo PDF."));
    reader.readAsDataURL(file);
  });
}

export function PdfCatalogImporter({
  siteCategories,
  existingSkus,
  onApplyToForm,
}: PdfCatalogImporterProps) {
  const qc = useQueryClient();
  const [open, setOpen] = useState(false);
  const [analyzing, setAnalyzing] = useState(false);
  const [importing, setImporting] = useState(false);
  const [creatingCats, setCreatingCats] = useState(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [catalogTitle, setCatalogTitle] = useState("");
  const [rows, setRows] = useState<DraftRow[]>([]);
  const [autoCreateCategories, setAutoCreateCategories] = useState(true);
  const [useAi, setUseAi] = useState(false);

  const siteCategorySet = useMemo(
    () => new Set(siteCategories.map((c) => normalizeCategoryName(c).toLowerCase())),
    [siteCategories],
  );

  const missingCategories = useMemo(() => {
    const list: string[] = [];
    const seen = new Set<string>();
    for (const r of rows) {
      const clean = normalizeCategoryName(r.category);
      if (!clean) continue;
      const key = clean.toLowerCase();
      if (!siteCategorySet.has(key) && !seen.has(key)) {
        seen.add(key);
        list.push(clean);
      }
    }
    return list;
  }, [rows, siteCategorySet]);

  const selectableCategoryOptions = useMemo(() => {
    const merged = [...siteCategories];
    const seen = new Set(merged.map((c) => c.toLowerCase()));
    for (const r of rows) {
      const clean = normalizeCategoryName(r.category);
      if (clean && !seen.has(clean.toLowerCase())) {
        seen.add(clean.toLowerCase());
        merged.push(clean);
      }
    }
    return merged.sort((a, b) => a.localeCompare(b, "pt-BR"));
  }, [siteCategories, rows]);

  function loadResult(res: CatalogPdfExtractionResult) {
    setCatalogTitle(res.catalogTitle);
    setRows(
      res.products.map((p, idx) => ({
        ...p,
        _rowId: `${p.sku}-${idx}`,
        selected: !existingSkus.has(p.sku.toUpperCase()),
      })),
    );
    toast.success(`${res.products.length} equipamento(s) extraído(s) do catálogo PDF`);
  }

  async function handleFileUpload(files: File[]) {
    const first = files[0];
    if (!first) return;
    const isPdf = (f: File) => f.type === "application/pdf" || /\.pdf$/i.test(f.name);
    const isImage = (f: File) => /^image\/(jpeg|png|webp)$/.test(f.type);
    if (!files.every((f) => isPdf(f) || isImage(f))) {
      toast.error("Envie PDF, JPG, PNG ou WEBP.");
      return;
    }
    const limit = useAi ? 15 : 50;
    if (files.some((f) => f.size > (isPdf(f) ? limit : 5) * 1024 * 1024)) {
      toast.error(`Limite por arquivo: PDF até ${limit} MB, imagem até 5 MB.`);
      return;
    }

    setErrorMsg(null);
    setAnalyzing(true);
    try {
      if (useAi && files.length === 1 && isPdf(first)) {
        const pdfBase64 = await fileToBase64(first);
        const res = await extractCatalogPdfFn({
          data: { pdfBase64, fileName: first.name, siteCategories },
        });
        loadResult(res);
        return;
      }
      const drafts: LocalDraft[] = [];
      for (const file of files) {
        if (isImage(file)) {
          drafts.push(draftFromImage(file, siteCategories));
          continue;
        }
        const res = await draftsFromPdf(file, siteCategories);
        drafts.push(...res.drafts);
        if (res.totalPages > res.drafts.length) {
          toast.warning(`Foram lidas ${res.drafts.length} de ${res.totalPages} páginas.`);
        }
      }
      setCatalogTitle(files.length === 1 ? first.name : `${files.length} arquivos`);
      setRows(
        drafts.map((d, idx) => ({
          ...d,
          preview: d.photo ? URL.createObjectURL(d.photo) : "",
          _rowId: `${d.sku}-${idx}`,
          selected: !existingSkus.has(d.sku.toUpperCase()),
        })),
      );
      toast.success(`${drafts.length} item(ns) lido(s). Revise antes de cadastrar.`);
    } catch (err) {
      const message = err instanceof Error ? err.message : "Erro ao processar o arquivo.";
      setErrorMsg(message);
      toast.error(message);
    } finally {
      setAnalyzing(false);
    }
  }

  function handleLoadAttachedCatalog(
    catalog:
      | typeof ATTACHED_RHINO_CATALOG
      | typeof ATTACHED_REFRIRANGEL_CATALOG
      | typeof ATTACHED_SUPRITECS_CATALOG
      | typeof ATTACHED_UPX_CATALOG
      | typeof ATTACHED_FRILUX_CATALOG
      | typeof ATTACHED_COPAMETAL_CATALOG,
    items: ReadonlyArray<CatalogPdfProduct & { tag?: string | null }>,
  ) {
    setErrorMsg(null);
    loadResult({
      catalogTitle: catalog.label,
      detectedCategories: Array.from(new Set(items.map((p) => p.category))),
      products: items.map((p) => ({
        sku: p.sku,
        name: p.name,
        category: p.category,
        catalogSection: p.catalogSection,
        brand: p.brand,
        model: p.model,
        condition: p.condition,
        dimensions: p.dimensions,
        spec: p.spec,
        warranty: p.warranty,
        stock: p.stock,
        image_url: p.image_url ?? null,
        description: p.description,
      })),
    });
  }

  async function handleAnalyzeAttachedCatalog(
    catalog:
      | typeof ATTACHED_RHINO_CATALOG
      | typeof ATTACHED_REFRIRANGEL_CATALOG
      | typeof ATTACHED_SUPRITECS_CATALOG
      | typeof ATTACHED_UPX_CATALOG,
  ) {
    setErrorMsg(null);
    setAnalyzing(true);
    try {
      const res = await extractCatalogPdfFn({
        data: {
          preset: catalog.id,
          fileName: catalog.label,
          siteCategories,
        },
      });
      loadResult(res);
    } catch (err) {
      const message = err instanceof Error ? err.message : "Erro ao analisar o catálogo anexo.";
      setErrorMsg(message);
      toast.error(message);
    } finally {
      setAnalyzing(false);
    }
  }

  function updateRow(rowId: string, patch: Partial<DraftRow>) {
    setRows((prev) => prev.map((r) => (r._rowId === rowId ? { ...r, ...patch } : r)));
  }

  async function ensureSiteCategories(targets: string[]): Promise<number> {
    let created = 0;
    for (const cat of targets) {
      const clean = normalizeCategoryName(cat);
      if (!clean) continue;
      if (siteCategorySet.has(clean.toLowerCase())) continue;
      const res = await addCategory(clean);
      if (res.ok) created += 1;
    }
    if (created > 0) {
      await qc.invalidateQueries({ queryKey: ["categories"] });
    }
    return created;
  }

  async function handleCreateMissingCategoriesNow() {
    if (missingCategories.length === 0) return;
    setCreatingCats(true);
    try {
      const created = await ensureSiteCategories(missingCategories);
      if (created > 0) {
        toast.success(`${created} categoria(s) adicionada(s) ao site`);
      } else {
        toast.info("As categorias já existem no site.");
      }
    } finally {
      setCreatingCats(false);
    }
  }

  async function handleImportSelected() {
    const selectedRows = rows.filter((r) => r.selected);
    if (selectedRows.length === 0) {
      toast.error("Selecione ao menos um equipamento para cadastrar.");
      return;
    }

    if (selectedRows.some((r) => !r.name.trim() || !r.category)) {
      toast.error("Preencha o nome e a categoria de todos os itens selecionados.");
      return;
    }

    setImporting(true);
    setErrorMsg(null);
    try {
      if (autoCreateCategories) {
        await ensureSiteCategories(selectedRows.map((r) => r.category));
      }

      let inserted = 0;
      let skippedDuplicate = 0;
      let failed = 0;

      for (const item of selectedRows) {
        const sku = item.sku.trim().toUpperCase().slice(0, 40);
        if (!sku || existingSkus.has(sku)) {
          skippedDuplicate += 1;
          continue;
        }
        const category = normalizeCategoryName(item.category);
        let imageUrl = item.image_url || null;
        if (item.photo) {
          try {
            imageUrl = await uploadEquipmentPhoto(item.photo);
          } catch {
            failed += 1;
            continue;
          }
        }
        const { error } = await supabase.from("equipments").insert({
          sku,
          name: item.name.trim().slice(0, 150),
          category,
          brand: item.brand.trim().slice(0, 60),
          model: item.model.trim().slice(0, 60),
          condition: item.condition,
          tag: null,
          dimensions: item.dimensions.trim().slice(0, 80),
          spec: item.spec.trim().slice(0, 150),
          warranty: item.warranty.trim().slice(0, 60) || null,
          stock: Math.max(
            0,
            Math.min(9999, Math.round(Number.isFinite(item.stock) ? item.stock : 1)),
          ),
          image_url: imageUrl,
          description: item.description.trim().slice(0, 2000),
        });
        if (error) {
          if (error.code === "23505") skippedDuplicate += 1;
          else failed += 1;
        } else {
          inserted += 1;
        }
      }

      await qc.invalidateQueries({ queryKey: ["equipments"] });
      await qc.invalidateQueries({ queryKey: ["categories"] });

      if (inserted > 0) {
        const extra =
          skippedDuplicate > 0
            ? ` (${skippedDuplicate} já existente${skippedDuplicate > 1 ? "s" : ""})`
            : "";
        toast.success(`${inserted} equipamento(s) cadastrado(s) na loja${extra}`);
        setRows((prev) => prev.map((r) => (r.selected ? { ...r, selected: false } : r)));
      } else if (skippedDuplicate > 0) {
        toast.warning("Todos os itens selecionados já possuem SKU cadastrado.");
      }
      if (failed > 0) {
        toast.error(`${failed} item(ns) não puderam ser salvos.`);
      }
    } finally {
      setImporting(false);
    }
  }

  const selectedCount = rows.filter((r) => r.selected).length;

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button
          type="button"
          variant="outline"
          className="gap-2 border-primary/30 text-primary hover:bg-primary/5"
        >
          <FileUp className="size-4" /> Importar catálogo em PDF
        </Button>
      </DialogTrigger>
      <DialogContent className="max-h-[90vh] max-w-5xl overflow-y-auto">
        <DialogHeader>
          <DialogTitle className="font-serif text-xl text-primary">
            Importar Produtos e Descrições de Catálogo em PDF
          </DialogTitle>
          <DialogDescription>
            Envie um catálogo em PDF ou utilize os catálogos anexos (Rhino Brasil, RefriRangel,
            Supritecs, UPX Solution, Frilux e Copa Metal) para extrair automaticamente nomes, SKUs,
            especificações, descrições técnicas e vincular às categorias do site.
          </DialogDescription>
        </DialogHeader>

        <div className="grid gap-4 rounded-lg border border-border bg-muted/40 p-4 md:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor="pdf-catalog-upload" className="font-bold text-primary">
              Enviar catálogo em PDF ou fotos de produtos
            </Label>
            <Input
              id="pdf-catalog-upload"
              type="file"
              multiple
              accept="application/pdf,image/jpeg,image/png,image/webp"
              disabled={analyzing || importing}
              onChange={(e) => {
                const files = Array.from(e.target.files ?? []);
                e.target.value = "";
                void handleFileUpload(files);
              }}
            />
            <p className="text-xs text-muted-foreground">
              Cada página do PDF vira um item, com texto e imagem. PDF escaneado ou foto: digite o
              nome e a descrição.
            </p>
            <label className="flex cursor-pointer items-center gap-2 text-xs text-muted-foreground">
              <Checkbox checked={useAi} onCheckedChange={(v) => setUseAi(Boolean(v))} />
              Extrair PDF com IA (precisa da chave GEMINI_API_KEY no servidor)
            </label>
          </div>

          <div className="space-y-3">
            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" /> {ATTACHED_RHINO_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Batedeiras planetárias, masseiras, moedor de carne, serras fita, mixer e
                  seladoras.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2 pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(ATTACHED_RHINO_CATALOG, RHINO_CATALOG_PRODUCTS)
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  onClick={() => handleAnalyzeAttachedCatalog(ATTACHED_RHINO_CATALOG)}
                  disabled={analyzing || importing}
                >
                  {analyzing ? <Loader2 className="size-4 animate-spin" /> : null}
                  {analyzing ? "Analisando..." : "Extrair via IA"}
                </Button>
                <a
                  href={ATTACHED_RHINO_CATALOG.href}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-1 text-xs font-bold text-gold-deep hover:underline"
                >
                  Abrir PDF <ExternalLink className="size-3.5" />
                </a>
              </div>
            </div>

            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" />{" "}
                  {ATTACHED_REFRIRANGEL_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Vitrines refrigeradas e secas, balcão caixa, balcão Pop, geladeiras 4/6 portas e
                  balcões encosto.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2 pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(
                      ATTACHED_REFRIRANGEL_CATALOG,
                      REFRIRANGEL_CATALOG_PRODUCTS,
                    )
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  onClick={() => handleAnalyzeAttachedCatalog(ATTACHED_REFRIRANGEL_CATALOG)}
                  disabled={analyzing || importing}
                >
                  {analyzing ? <Loader2 className="size-4 animate-spin" /> : null}
                  {analyzing ? "Analisando..." : "Extrair via IA"}
                </Button>
                <a
                  href={ATTACHED_REFRIRANGEL_CATALOG.href}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-1 text-xs font-bold text-gold-deep hover:underline"
                >
                  Abrir PDF <ExternalLink className="size-3.5" />
                </a>
              </div>
            </div>

            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" /> {ATTACHED_SUPRITECS_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Estufas porta pizza, vidro sobre vidro, em linha e duplas, fritadeiras,
                  churrasqueira, secador de pastel, rechaud, copeira e marmiteiro.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2 pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(
                      ATTACHED_SUPRITECS_CATALOG,
                      SUPRITECS_CATALOG_PRODUCTS,
                    )
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  onClick={() => handleAnalyzeAttachedCatalog(ATTACHED_SUPRITECS_CATALOG)}
                  disabled={analyzing || importing}
                >
                  {analyzing ? <Loader2 className="size-4 animate-spin" /> : null}
                  {analyzing ? "Analisando..." : "Extrair via IA"}
                </Button>
                <a
                  href={ATTACHED_SUPRITECS_CATALOG.href}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-1 text-xs font-bold text-gold-deep hover:underline"
                >
                  Abrir PDF <ExternalLink className="size-3.5" />
                </a>
              </div>
            </div>

            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" /> {ATTACHED_UPX_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Balanças Thunder, EA, Wind D3, industriais Blue/Slim e Linha Care, combos de
                  automação, checkout, impressoras térmicas e fatiadores de frios.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2 pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(ATTACHED_UPX_CATALOG, UPX_CATALOG_PRODUCTS)
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  onClick={() => handleAnalyzeAttachedCatalog(ATTACHED_UPX_CATALOG)}
                  disabled={analyzing || importing}
                >
                  {analyzing ? <Loader2 className="size-4 animate-spin" /> : null}
                  {analyzing ? "Analisando..." : "Extrair via IA"}
                </Button>
                <a
                  href={ATTACHED_UPX_CATALOG.href}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-1 text-xs font-bold text-gold-deep hover:underline"
                >
                  Abrir PDF <ExternalLink className="size-3.5" />
                </a>
              </div>
            </div>
            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" /> {ATTACHED_FRILUX_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Expositores, cervejeiras, conservadores, minicâmaras, balcões, vitrines e buffets.
                </p>
              </div>
              <div className="pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(ATTACHED_FRILUX_CATALOG, FRILUX_CATALOG_PRODUCTS)
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
              </div>
            </div>
            <div className="flex flex-col justify-between gap-2 rounded-md border border-border bg-card p-3">
              <div>
                <p className="flex items-center gap-1.5 text-sm font-bold text-primary">
                  <FileText className="size-4 text-gold-deep" /> {ATTACHED_COPAMETAL_CATALOG.label}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  Panificação, chapeiras, fogões, fornos, engenhos de cana e multiprocessador.
                </p>
              </div>
              <div className="pt-1">
                <Button
                  type="button"
                  size="sm"
                  onClick={() =>
                    handleLoadAttachedCatalog(
                      ATTACHED_COPAMETAL_CATALOG,
                      COPAMETAL_CATALOG_PRODUCTS,
                    )
                  }
                  disabled={analyzing || importing}
                >
                  <Sparkles className="size-4" /> Carregar itens
                </Button>
              </div>
            </div>
          </div>
        </div>

        <div className="rounded-md border border-border bg-card p-3 text-xs">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="flex items-center gap-1.5 font-bold text-primary">
              <Tags className="size-3.5" /> Categorias ativas no site ({siteCategories.length}):
              <span className="font-normal text-muted-foreground">
                {siteCategories.length > 0
                  ? siteCategories.join(" • ")
                  : "Nenhuma categoria cadastrada"}
              </span>
            </p>
            {missingCategories.length > 0 && (
              <Button
                type="button"
                size="sm"
                variant="outline"
                onClick={handleCreateMissingCategoriesNow}
                disabled={creatingCats}
                className="h-7 text-xs"
              >
                <Plus className="size-3.5" /> Adicionar novas ({missingCategories.join(", ")})
              </Button>
            )}
          </div>
          {missingCategories.length > 0 && (
            <label className="mt-2 flex cursor-pointer items-center gap-2 text-muted-foreground">
              <Checkbox
                checked={autoCreateCategories}
                onCheckedChange={(v) => setAutoCreateCategories(Boolean(v))}
              />
              Criar automaticamente as categorias novas no site ao cadastrar os produtos
              selecionados
            </label>
          )}
        </div>

        {errorMsg && (
          <div
            role="alert"
            className="rounded-md border border-destructive/30 bg-destructive/10 p-3 text-sm text-destructive"
          >
            {errorMsg}
          </div>
        )}

        {analyzing && (
          <div className="flex items-center justify-center gap-3 rounded-lg border border-dashed border-border py-10 text-sm text-muted-foreground">
            <Loader2 className="size-5 animate-spin text-primary" />
            Lendo páginas, especificações e descrições do catálogo em PDF...
          </div>
        )}

        {!analyzing && rows.length > 0 && (
          <div className="space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border pb-2">
              <div>
                <p className="font-serif text-base font-bold text-primary">
                  {catalogTitle} — {rows.length} equipamento{rows.length === 1 ? "" : "s"}{" "}
                  identificado{rows.length === 1 ? "" : "s"}
                </p>
                <p className="text-xs text-muted-foreground">
                  Revise a categoria do site e a descrição técnica de cada item, ou carregue um
                  produto direto no formulário.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <select
                  aria-label="Aplicar categoria aos selecionados"
                  value=""
                  onChange={(e) => {
                    const category = e.target.value;
                    setRows((prev) => prev.map((r) => (r.selected ? { ...r, category } : r)));
                  }}
                  className="h-8 rounded-md border border-input bg-background px-2 text-xs"
                >
                  <option value="" disabled>
                    Categoria para os selecionados
                  </option>
                  {selectableCategoryOptions.map((cat) => (
                    <option key={cat} value={cat}>
                      {cat}
                    </option>
                  ))}
                </select>
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  onClick={() =>
                    setRows((prev) =>
                      prev.map((r) => ({
                        ...r,
                        selected: !existingSkus.has(r.sku.trim().toUpperCase()),
                      })),
                    )
                  }
                >
                  Selecionar novos
                </Button>
                <Button
                  type="button"
                  size="sm"
                  variant="ghost"
                  onClick={() => setRows((prev) => prev.map((r) => ({ ...r, selected: false })))}
                >
                  Limpar seleção
                </Button>
              </div>
            </div>

            <div className="space-y-3">
              {rows.map((item) => {
                const duplicate = existingSkus.has(item.sku.trim().toUpperCase());
                return (
                  <div
                    key={item._rowId}
                    className={`rounded-lg border p-4 transition-colors ${
                      item.selected ? "border-primary/40 bg-card" : "border-border bg-muted/20"
                    }`}
                  >
                    <div className="flex flex-wrap items-start justify-between gap-3">
                      <label className="flex cursor-pointer items-center gap-2.5">
                        <Checkbox
                          checked={item.selected}
                          onCheckedChange={(v) => updateRow(item._rowId, { selected: Boolean(v) })}
                          aria-label={`Selecionar ${item.name}`}
                        />
                        {(item.preview || item.image_url) && (
                          <img
                            src={item.preview || item.image_url || ""}
                            alt={item.name}
                            className="size-10 shrink-0 rounded border border-border bg-white object-contain p-0.5"
                            loading="lazy"
                          />
                        )}
                        <span className="font-serif text-base font-bold text-primary">
                          {item.name}
                        </span>
                        {item.catalogSection && (
                          <span className="rounded bg-muted px-2 py-0.5 text-xs text-muted-foreground">
                            Catálogo: {item.catalogSection}
                          </span>
                        )}
                        {duplicate && (
                          <span className="inline-flex items-center gap-1 rounded bg-gold-container px-2 py-0.5 text-xs font-bold text-gold-deep">
                            <CheckCircle2 className="size-3" /> SKU já cadastrado
                          </span>
                        )}
                      </label>

                      <Button
                        type="button"
                        size="sm"
                        variant="outline"
                        onClick={async () => {
                          try {
                            const image_url = item.photo
                              ? await uploadEquipmentPhoto(item.photo)
                              : item.image_url;
                            onApplyToForm({ ...item, image_url });
                            setOpen(false);
                          } catch {
                            toast.error("Não foi possível enviar a foto.");
                          }
                        }}
                      >
                        Preencher no formulário
                      </Button>
                    </div>

                    <div className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
                      <div className="space-y-1">
                        <Label className="text-xs">Nome</Label>
                        <Input
                          value={item.name}
                          maxLength={150}
                          onChange={(e) => updateRow(item._rowId, { name: e.target.value })}
                          className="h-8 text-sm"
                        />
                      </div>
                      <div className="space-y-1">
                        <Label className="text-xs">SKU</Label>
                        <Input
                          value={item.sku}
                          maxLength={40}
                          onChange={(e) =>
                            updateRow(item._rowId, { sku: e.target.value.toUpperCase() })
                          }
                          className="h-8 font-mono text-xs"
                        />
                      </div>
                      <div className="space-y-1">
                        <Label className="text-xs">Categoria do site</Label>
                        <select
                          value={item.category}
                          onChange={(e) => updateRow(item._rowId, { category: e.target.value })}
                          className="h-8 w-full rounded-md border border-input bg-background px-2 text-xs"
                        >
                          <option value="">Escolha a categoria</option>
                          {selectableCategoryOptions.map((cat) => (
                            <option key={cat} value={cat}>
                              {cat}
                              {!siteCategorySet.has(cat.toLowerCase()) ? " (nova)" : ""}
                            </option>
                          ))}
                        </select>
                      </div>
                      <div className="space-y-1">
                        <Label className="text-xs">Marca / Modelo</Label>
                        <div className="grid grid-cols-2 gap-1.5">
                          <Input
                            value={item.brand}
                            placeholder="Marca"
                            maxLength={60}
                            onChange={(e) => updateRow(item._rowId, { brand: e.target.value })}
                            className="h-8 text-xs"
                          />
                          <Input
                            value={item.model}
                            placeholder="Modelo"
                            maxLength={60}
                            onChange={(e) => updateRow(item._rowId, { model: e.target.value })}
                            className="h-8 text-xs"
                          />
                        </div>
                      </div>
                      <div className="space-y-1">
                        <Label className="text-xs">Dimensões (L x P x A)</Label>
                        <Input
                          value={item.dimensions}
                          maxLength={80}
                          onChange={(e) => updateRow(item._rowId, { dimensions: e.target.value })}
                          className="h-8 text-xs"
                        />
                      </div>
                      <div className="space-y-1 sm:col-span-2 lg:col-span-3">
                        <Label className="text-xs">Especificação curta</Label>
                        <Input
                          value={item.spec}
                          maxLength={150}
                          onChange={(e) => updateRow(item._rowId, { spec: e.target.value })}
                          className="h-8 text-xs"
                        />
                      </div>
                      <div className="space-y-1 sm:col-span-2 lg:col-span-4">
                        <Label className="text-xs">Descrição técnica</Label>
                        <Textarea
                          rows={2}
                          value={item.description}
                          maxLength={2000}
                          onChange={(e) => updateRow(item._rowId, { description: e.target.value })}
                          className="text-xs"
                        />
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        )}

        <DialogFooter className="gap-2 border-t border-border pt-3">
          <Button type="button" variant="outline" onClick={() => setOpen(false)}>
            Fechar
          </Button>
          {rows.length > 0 && (
            <Button
              type="button"
              onClick={handleImportSelected}
              disabled={importing || selectedCount === 0}
            >
              {importing ? (
                <Loader2 className="size-4 animate-spin" />
              ) : (
                <Plus className="size-4" />
              )}
              {importing
                ? "Cadastrando..."
                : `Cadastrar selecionado${selectedCount === 1 ? "" : "s"} (${selectedCount})`}
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
