/** Reads catalogs inside the browser: no AI key and no upload of the PDF to the server. */
import { matchCategoryByKeywords, type CatalogPdfProduct } from "@/lib/catalog-pdf";

export type TextLine = { text: string; size: number };
export type LocalDraft = CatalogPdfProduct & { photo: File | null };

const MAX_PAGES = 60;

export function parsePageLines(lines: TextLine[]) {
  const clean = lines
    .map((l) => ({ text: l.text.replace(/\s+/g, " ").trim(), size: l.size }))
    .filter((l) => l.text);
  // The product title is usually the largest text that is not a price.
  const title = clean
    .filter((l) => (l.text.match(/\p{L}/gu)?.length ?? 0) >= 4 && !l.text.includes("R$"))
    .reduce<TextLine | null>((best, l) => (!best || l.size > best.size ? l : best), null);
  const name = title?.text.slice(0, 150) ?? "";
  const description = clean
    .filter((l) => l !== title)
    .map((l) => l.text)
    .join("\n")
    .slice(0, 2000);
  const code = /\b[A-Z]{2,8}-?\d{1,5}[A-Z]?\b/;
  const sku = (name.match(code) ?? description.match(code))?.[0] ?? "";
  return { name, description, sku };
}

function draft(
  parsed: { name: string; description: string; sku: string },
  photo: File | null,
  siteCategories: string[],
): LocalDraft {
  const sku = parsed.sku || `CAT-${crypto.randomUUID().slice(0, 8).toUpperCase()}`;
  return {
    sku,
    name: parsed.name,
    category: matchCategoryByKeywords(parsed.name, siteCategories),
    catalogSection: "",
    brand: "",
    model: parsed.sku,
    condition: "Novo",
    dimensions: "",
    spec: "",
    warranty: "Garantia de fábrica",
    stock: 1,
    image_url: null,
    description: parsed.description,
    photo,
  };
}

/** A product picture (JPG, PNG or WEBP): the person types the name and description. */
export function draftFromImage(file: File, siteCategories: string[]): LocalDraft {
  const base = file.name.replace(/\.[^.]+$/, "").replace(/[_]+/g, " ");
  const name = /\p{L}{3}/u.test(base) ? base.trim().slice(0, 150) : "";
  return draft({ name, description: "", sku: "" }, file, siteCategories);
}

/** One draft per page, with the page picture as the product photo. */
export async function draftsFromPdf(
  file: File,
  siteCategories: string[],
): Promise<{ drafts: LocalDraft[]; totalPages: number }> {
  const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
  const worker = await import("pdfjs-dist/legacy/build/pdf.worker.min.mjs?url");
  pdfjs.GlobalWorkerOptions.workerSrc = worker.default;

  const task = pdfjs.getDocument({ data: new Uint8Array(await file.arrayBuffer()) });
  const pdf = await task.promise;
  const drafts: LocalDraft[] = [];
  try {
    for (let n = 1; n <= Math.min(pdf.numPages, MAX_PAGES); n += 1) {
      const page = await pdf.getPage(n);
      const content = await page.getTextContent();
      const lines: TextLine[] = [];
      let text = "";
      let size = 0;
      let lastY: number | null = null;
      const flush = () => {
        if (text.trim()) lines.push({ text, size });
        text = "";
        size = 0;
      };
      for (const item of content.items) {
        if (!("str" in item)) continue;
        const y = item.transform[5] as number;
        if (lastY !== null && Math.abs(y - lastY) > 2) flush();
        lastY = y;
        text += item.str;
        size = Math.max(size, item.height);
      }
      flush();

      const base = page.getViewport({ scale: 1 });
      const viewport = page.getViewport({ scale: 1000 / Math.max(base.width, base.height) });
      const canvas = document.createElement("canvas");
      canvas.width = Math.round(viewport.width);
      canvas.height = Math.round(viewport.height);
      await page.render({ canvas, viewport }).promise;
      const blob = await new Promise<Blob | null>((resolve) =>
        canvas.toBlob(resolve, "image/jpeg", 0.82),
      );
      const photo = blob
        ? new File([blob], `catalogo-pagina-${n}.jpg`, { type: "image/jpeg" })
        : null;
      drafts.push(draft(parsePageLines(lines), photo, siteCategories));
    }
    return { drafts, totalPages: pdf.numPages };
  } finally {
    await task.destroy();
  }
}
