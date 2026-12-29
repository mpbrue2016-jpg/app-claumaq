import fs from "node:fs/promises";
import path from "node:path";
import { GoogleGenAI } from "@google/genai";
import { normalizeCatalogExtraction, type CatalogPdfExtractionResult } from "@/lib/catalog-pdf";

const ATTACHED_RHINO_PDF_REL =
  "public/assets/aistudio/RHINO_BRASIL_Cat_logo_2025-2026_V3_458496ef.pdf";
const ATTACHED_REFRIRANGEL_PDF_REL =
  "public/assets/aistudio/RefriRangel_Cat_logo_II__1__a17c4f51.pdf";
const ATTACHED_SUPRITECS_PDF_REL =
  "public/assets/aistudio/SUPRITECS_CAT_LOGO_2025__1__cd620a52.pdf";
const ATTACHED_UPX_PDF_REL =
  "public/assets/aistudio/Catalo_Geral_UPX_Interativo_03_26__1__87290301.pdf";
const MAX_PDF_BYTES = 15 * 1024 * 1024;

const EXTRACTION_SCHEMA = {
  type: "object",
  properties: {
    catalogTitle: {
      type: "string",
      description: "Nome ou título do catálogo identificado no PDF.",
    },
    products: {
      type: "array",
      description: "Lista completa de equipamentos/produtos extraídos do catálogo PDF.",
      items: {
        type: "object",
        properties: {
          sku: {
            type: "string",
            description:
              "Código/SKU principal do modelo em maiúsculas (ex.: BATI-10B110, AMASA-10B110, EVAC-20B110). Se houver duas voltagens com sufixo 110/220, use o código principal ou combine de forma curta até 40 caracteres.",
          },
          name: {
            type: "string",
            description:
              "Nome claro do equipamento em português com capacidade/tamanho (ex.: Batedeira Planetária 10 L).",
          },
          category: {
            type: "string",
            description:
              "Categoria do equipamento compatível com as categorias do site quando aplicável (ex.: Padaria, Preparação, Cocção, Refrigeração, Mobiliário Inox) ou nova categoria adequada (ex.: Empacotamento).",
          },
          catalogSection: {
            type: "string",
            description:
              "Seção/categoria original informada no índice ou cabeçalho do PDF (ex.: Panificação).",
          },
          brand: {
            type: "string",
            description: "Marca/fabricante do catálogo (ex.: Rhino).",
          },
          model: {
            type: "string",
            description: "Código(s) de modelo conforme catálogo (ex.: BATI-10B110 / BATI-10B220).",
          },
          dimensions: {
            type: "string",
            description: "Dimensões em formato L x P x A com unidade (ex.: 42 x 45 x 62 cm).",
          },
          spec: {
            type: "string",
            description:
              "Resumo técnico curto de até 150 caracteres separado por '•' (ex.: 10 L • 400 W • 105-127V / 220V • 3 velocidades).",
          },
          warranty: {
            type: "string",
            description: "Garantia informada no catálogo ou 'Garantia de fábrica'.",
          },
          description: {
            type: "string",
            description:
              "Descrição técnica completa em português com capacidade, potência, velocidades, voltagens, materiais de fabricação, peso, acessórios inclusos e recursos de segurança.",
          },
        },
        required: [
          "sku",
          "name",
          "category",
          "catalogSection",
          "brand",
          "model",
          "dimensions",
          "spec",
          "description",
        ],
      },
    },
  },
  required: ["catalogTitle", "products"],
} as const;

function mapGeminiError(error: unknown): Error {
  const msg = error instanceof Error ? error.message : String(error);
  const lower = msg.toLowerCase();

  if (
    lower.includes("api_key_invalid") ||
    lower.includes("permission_denied") ||
    lower.includes("403")
  ) {
    return new Error(
      "A chave GEMINI_API_KEY está ausente, inválida ou sem permissão. Verifique Settings > Secrets no painel.",
    );
  }
  if (lower.includes("resource_exhausted") || lower.includes("429")) {
    return new Error(
      "Limite de requisições da API Gemini atingido no momento. Aguarde alguns instantes e tente novamente.",
    );
  }
  if (lower.includes("not_found") || lower.includes("404")) {
    return new Error("Modelo ou endpoint Gemini não encontrado para extração de catálogo.");
  }
  return new Error(`Não foi possível analisar o catálogo PDF: ${msg}`);
}

export async function extractCatalogProductsFromPdf(params: {
  pdfBase64?: string | undefined;
  preset?:
    "rhino-2025-2026" | "refrirangel-catalogo-ii" | "supritecs-2025" | "upx-2026" | undefined;
  fileName?: string | undefined;
  siteCategories: string[];
}): Promise<CatalogPdfExtractionResult> {
  const apiKey = process.env["GEMINI_API_KEY"]?.trim();
  if (!apiKey) {
    throw new Error(
      "GEMINI_API_KEY não configurada no servidor. Configure a chave em Settings > Secrets para importar catálogos em PDF.",
    );
  }

  let base64Data = params.pdfBase64?.trim() ?? "";

  if (
    params.preset === "rhino-2025-2026" ||
    params.preset === "refrirangel-catalogo-ii" ||
    params.preset === "supritecs-2025" ||
    params.preset === "upx-2026"
  ) {
    const rel =
      params.preset === "refrirangel-catalogo-ii"
        ? ATTACHED_REFRIRANGEL_PDF_REL
        : params.preset === "supritecs-2025"
          ? ATTACHED_SUPRITECS_PDF_REL
          : params.preset === "upx-2026"
            ? ATTACHED_UPX_PDF_REL
            : ATTACHED_RHINO_PDF_REL;
    const absPath = path.resolve(process.cwd(), rel);
    const buffer = await fs.readFile(absPath);
    base64Data = buffer.toString("base64");
  }

  if (!base64Data) {
    throw new Error("Envie um arquivo PDF válido para realizar a extração.");
  }

  if (base64Data.startsWith("data:")) {
    const commaIdx = base64Data.indexOf(",");
    base64Data = commaIdx >= 0 ? base64Data.slice(commaIdx + 1) : base64Data;
  }

  const decoded = Buffer.from(base64Data, "base64");
  if (decoded.byteLength === 0) {
    throw new Error("O arquivo PDF enviado está vazio.");
  }
  if (decoded.byteLength > MAX_PDF_BYTES) {
    throw new Error("O catálogo PDF ultrapassa o limite de 15 MB.");
  }
  if (!decoded.subarray(0, 5).toString("ascii").startsWith("%PDF-")) {
    throw new Error("O arquivo enviado não possui assinatura válida de documento PDF.");
  }

  const categoriesList =
    params.siteCategories.length > 0
      ? params.siteCategories.join(", ")
      : "Cocção, Mobiliário Inox, Padaria, Preparação, Refrigeração";

  const ai = new GoogleGenAI({
    apiKey,
    httpOptions: { headers: { "User-Agent": "aistudio-build" } },
  });

  const systemInstruction = [
    "Você é um especialista técnico em equipamentos de gastronomia, panificação, açougue e refrigeração industrial para a loja CLAUMAQ Equipamentos.",
    "Analise todas as páginas do catálogo PDF enviado e extraia todos os equipamentos e produtos vendáveis listados no catálogo.",
    "Escreva todas as descrições, especificações e nomes em português brasileiro claro e profissional (corrigindo eventuais termos em espanhol como 'Acero inoxidable' para 'Aço inoxidável' e 'Peso del equipo' para 'Peso').",
    `Categorias atualmente cadastradas no site CLAUMAQ: [${categoriesList}].`,
    "Sempre que o equipamento pertencer a uma das categorias existentes no site (por exemplo: Batedeiras e Masseiras -> 'Padaria'; Moedores de Carne, Serras Fita, Mixers e Fatiadores -> 'Preparação'; Fornos e Fritadeiras -> 'Cocção'; Geladeiras e Freezers -> 'Refrigeração'; Mesas e Bancadas -> 'Mobiliário Inox'), use exatamente o nome da categoria do site.",
    "Caso um produto não se encaixe bem em nenhuma categoria atual do site (por exemplo, Seladoras a Vácuo e Sacos para Vácuo), use uma categoria objetiva em português como 'Empacotamento'.",
    "Na descrição técnica ('description'), inclua todos os dados relevantes do produto: capacidade, potência do motor/elétrica, velocidades/ciclos, opções de voltagem, materiais de estrutura/tigela/lâminas, dimensões detalhadas, peso, acessórios inclusos e recursos de segurança.",
    "Mantenha 'spec' conciso (<= 150 caracteres) e 'dimensions' no padrão 'Largura x Profundidade x Altura cm'.",
  ].join(" ");

  const promptText = `Extraia todos os produtos do catálogo${params.fileName ? ` (${params.fileName})` : ""} em JSON estruturado, mapeando para as categorias do site: ${categoriesList}.`;

  try {
    const interaction = await ai.interactions.create({
      model: "gemini-4-hydrogen",
      system_instruction: systemInstruction,
      input: [
        {
          type: "document",
          mime_type: "application/pdf",
          data: base64Data,
        },
        {
          type: "text",
          text: promptText,
        },
      ],
      response_format: {
        type: "text",
        mime_type: "application/json",
        schema: EXTRACTION_SCHEMA as unknown as Record<string, unknown>,
      },
      store: false,
    });

    const jsonStr = interaction.output_text?.trim();
    if (!jsonStr) {
      throw new Error("O modelo não retornou dados estruturados para este PDF.");
    }

    const parsedJson = JSON.parse(jsonStr) as unknown;
    const normalized = normalizeCatalogExtraction(parsedJson, params.siteCategories);
    if (normalized.products.length === 0) {
      throw new Error("Nenhum produto identificável foi encontrado nas páginas deste PDF.");
    }
    return normalized;
  } catch (err) {
    if (err instanceof SyntaxError) {
      throw new Error("Falha ao interpretar a resposta estruturada do catálogo PDF.");
    }
    if (err instanceof Error && err.message.startsWith("Nenhum produto")) {
      throw err;
    }
    throw mapGeminiError(err);
  }
}
