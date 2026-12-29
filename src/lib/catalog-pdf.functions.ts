import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";
import type { CatalogPdfExtractionResult } from "@/lib/catalog-pdf";

const extractInputSchema = z
  .object({
    pdfBase64: z.string().optional(),
    preset: z
      .enum(["rhino-2025-2026", "refrirangel-catalogo-ii", "supritecs-2025", "upx-2026"])
      .optional(),
    fileName: z.string().max(200).optional(),
    siteCategories: z.array(z.string().max(40)).max(100).default([]),
  })
  .refine((v) => Boolean(v.pdfBase64) || Boolean(v.preset), {
    message: "Informe um arquivo PDF ou selecione o catálogo anexo.",
  });

export const extractCatalogPdfFn = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input: z.input<typeof extractInputSchema>) => extractInputSchema.parse(input))
  .handler(async ({ data, context }): Promise<CatalogPdfExtractionResult> => {
    const { data: isStaff, error: roleError } = await context.supabase.rpc("is_staff", {
      _user_id: context.userId,
    });
    if (roleError || !isStaff) {
      throw new Error("Acesso restrito à equipe comercial para importar catálogos.");
    }

    const { extractCatalogProductsFromPdf } = await import("@/lib/catalog-pdf.server");
    return extractCatalogProductsFromPdf(data);
  });
