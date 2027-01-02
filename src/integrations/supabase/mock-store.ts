import type { JwtPayload } from "@supabase/supabase-js";
import type { Database } from "./types";
import { REFRIRANGEL_CATALOG_PRODUCTS } from "@/lib/refrirangel-catalog-seed";
import { RHINO_CATALOG_PRODUCTS } from "@/lib/rhino-catalog-seed";
import { SUPRITECS_CATALOG_PRODUCTS } from "@/lib/supritecs-catalog-seed";
import { COPAMETAL_CATALOG_PRODUCTS } from "@/lib/copametal-catalog-seed";
import { FRILUX_CATALOG_PRODUCTS } from "@/lib/frilux-catalog-seed";
import { UPX_CATALOG_PRODUCTS } from "@/lib/upx-catalog-seed";

type Tables = Database["public"]["Tables"];
type TableName = keyof Tables;
type RowMap = { [K in TableName]: Tables[K]["Row"] };

export interface MockAuthUser {
  id: string;
  email: string;
  password: string;
  user_metadata: { full_name?: string };
  created_at: string;
}

export interface StoredObject {
  data: Uint8Array;
  contentType: string;
}

export interface MockStoreState {
  tables: {
    [K in TableName]: RowMap[K][];
  };
  users: MockAuthUser[];
  sequences: {
    quote_protocol: number;
    proposal_number: number;
    order_number: number;
  };
  storage: Map<string, StoredObject>;
}

export interface QueryFilter {
  column: string;
  value: unknown;
}

export interface QueryOrder {
  column: string;
  ascending: boolean;
}

export interface QueryPayload {
  table: TableName;
  operation: "select" | "insert" | "update" | "delete";
  columns?: string;
  filters?: QueryFilter[];
  orderBy?: QueryOrder[];
  limitCount?: number;
  values?: unknown;
  singleMode?: "single" | "maybeSingle" | null;
  countMode?: "exact" | null;
  head?: boolean;
  returning?: boolean;
}

export interface QueryResponse<T = unknown> {
  data: T | null;
  error: { message: string; code?: string; status?: number } | null;
  count?: number | null;
}

function makeUuid(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    const v = c === "x" ? r : (r & 0x3) | 0x8;
    return v.toString(16);
  });
}

function addDaysIsoDate(days: number): string {
  return new Date(Date.now() + days * 86_400_000).toISOString().slice(0, 10);
}

function createInitialState(): MockStoreState {
  const baseTime = new Date("2026-12-01T12:00:00.000Z").getTime();
  const iso = (offsetMin: number) => new Date(baseTime + offsetMin * 60_000).toISOString();

  return {
    tables: {
      equipment_categories: [
        { id: "cat-automacao", name: "Automação", created_at: iso(1) },
        { id: "cat-balancas", name: "Balanças", created_at: iso(2) },
        { id: "cat-coccao", name: "Cocção", created_at: iso(3) },
        { id: "cat-empacotamento", name: "Empacotamento", created_at: iso(4) },
        { id: "cat-mobiliario", name: "Mobiliário Inox", created_at: iso(5) },
        { id: "cat-padaria", name: "Padaria", created_at: iso(6) },
        { id: "cat-preparacao", name: "Preparação", created_at: iso(7) },
        { id: "cat-refrigeracao", name: "Refrigeração", created_at: iso(8) },
      ],
      equipments: [
        {
          id: "eq-clm-fc10",
          sku: "CLM-FC10",
          name: "Forno Combinado Elétrico 10 GNs",
          category: "Cocção",
          brand: "Prática",
          model: "C-MAX 10",
          condition: "Novo",
          tag: "Destaque",
          dimensions: "92 x 86 x 110 cm",
          spec: "220V/380V Trifásico • Vapor Direto",
          description:
            "Forno combinado profissional em aço inox 304 para cozinhas de alta produção, com controle digital de temperatura e injeção de vapor.",
          warranty: "Garantia de fábrica",
          stock: 2,
          image_url: "/__l5e/assets-v1/3325014a-a6a3-46ca-a705-6325b58cc1f7/CLM-FC10.jpg",
          active: true,
          created_at: iso(10),
        },
        {
          id: "eq-clm-ff300",
          sku: "CLM-FF300",
          name: "Fatiador de Frios Automático 300mm",
          category: "Preparação",
          brand: "Bermar",
          model: "BM-30 NR",
          condition: "Novo",
          tag: "Lançamento",
          dimensions: "62 x 52 x 48 cm",
          spec: "220V Monofásico • Lâmina 300mm",
          description:
            "Fatiador automático com proteção NR-12, disco em aço temperado e regulagem milimétrica para frios, queijos e carnes.",
          warranty: "Garantia de fábrica",
          stock: 3,
          image_url: "/__l5e/assets-v1/4487660e-31f8-4e21-a3e9-453ed7a81c98/CLM-FF300.jpg",
          active: true,
          created_at: iso(11),
        },
        {
          id: "eq-clm-bp20",
          sku: "CLM-BP20",
          name: "Batedeira Planetária Industrial 20L",
          category: "Padaria",
          brand: "G.Paniz",
          model: "BP-20",
          condition: "Usado Revisado",
          tag: "Oferta",
          dimensions: "54 x 66 x 88 cm",
          spec: "220V • 3 Velocidades • Cuba Inox",
          description:
            "Batedeira planetária revisada com garantia CLAUMAQ, acompanha globo, raquete e espiral para massas leves e médias.",
          warranty: "Garantia 90 dias",
          stock: 1,
          image_url: "/__l5e/assets-v1/83863402-ac34-44f4-861b-91347f6acb0f/CLM-BP20.jpg",
          active: true,
          created_at: iso(12),
        },
        {
          id: "eq-clm-gc04",
          sku: "CLM-GC04",
          name: "Geladeira Comercial Inox 4 Portas",
          category: "Refrigeração",
          brand: "Gelopar",
          model: "GPRO-4P",
          condition: "Novo",
          tag: "Destaque",
          dimensions: "140 x 78 x 205 cm",
          spec: "220V • +1°C a +7°C • 1.050 Litros",
          description:
            "Refrigerador vertical com controlador digital, degelo automático e prateleiras reguláveis para cozinha industrial.",
          warranty: "Garantia de fábrica",
          stock: 2,
          image_url: "/__l5e/assets-v1/5abb52cc-9ac1-45bc-be10-4c32ba398cad/CLM-GC04.jpg",
          active: true,
          created_at: iso(13),
        },
        {
          id: "eq-clm-fi02",
          sku: "CLM-FI02",
          name: "Fritadeira Industrial Dupla 2 Cubas",
          category: "Cocção",
          brand: "Venâncio",
          model: "FI-2C",
          condition: "Novo",
          tag: "Oferta",
          dimensions: "80 x 72 x 92 cm",
          spec: "Gás GLP • 2x 18 Litros • Termostato",
          description:
            "Fritadeira de piso em aço inoxidável com zona fria de óleo e recuperação térmica rápida para alta demanda.",
          warranty: "Garantia de fábrica",
          stock: 4,
          image_url: "/__l5e/assets-v1/b4dfcac3-2f4e-4af0-9dd0-55cde2dc37f3/CLM-FI02.jpg",
          active: true,
          created_at: iso(14),
        },
        {
          id: "eq-clm-mi190",
          sku: "CLM-MI190",
          name: "Mesa Bancada Inox 304 com Prateleira",
          category: "Mobiliário Inox",
          brand: "CLAUMAQ Inox",
          model: "MB-190",
          condition: "Novo",
          tag: "Lançamento",
          dimensions: "190 x 70 x 90 cm",
          spec: "Aço Inox 304 • Tampo Reforçado",
          description:
            "Bancada lisa sanitária com prateleira gradeada inferior e sapatas niveladoras para área de manipulação.",
          warranty: "Garantia de fábrica",
          stock: 6,
          image_url: "/__l5e/assets-v1/b565a41f-fc71-4de8-bee0-55056a2c3535/CLM-MI190.jpg",
          active: true,
          created_at: iso(15),
        },
        {
          id: "eq-clm-grcs3p",
          sku: "CLM-GRCS3P",
          name: "Refrigerador Inox 3 Portas Gelopar",
          category: "Refrigeração",
          brand: "Gelopar",
          model: "GRCS-3P",
          condition: "Usado Revisado",
          tag: "Oferta",
          dimensions: "185 x 78 x 205 cm",
          spec: "+1°C a +7°C • 220V",
          description:
            "Refrigerador comercial vertical de 3 portas em aço inox, ideal para cozinhas industriais, restaurantes, padarias e açougues. Equipamento revisado pela equipe técnica da CLAUMAQ em Osasco/SP, com controlador digital de temperatura, degelo automático e garantia de 90 dias.",
          warranty: "Garantia 90 dias",
          stock: 1,
          image_url: "/__l5e/assets-v1/27ca760d-4048-45aa-85b5-8047f23fc7c4/CLM-GRCS3P.jpg",
          active: true,
          created_at: iso(16),
        },
        ...[
          ...RHINO_CATALOG_PRODUCTS,
          ...REFRIRANGEL_CATALOG_PRODUCTS,
          ...SUPRITECS_CATALOG_PRODUCTS,
          ...UPX_CATALOG_PRODUCTS,
          ...FRILUX_CATALOG_PRODUCTS,
          ...COPAMETAL_CATALOG_PRODUCTS,
        ].map((item, idx) => ({
          id: `eq-seed-${item.sku.toLowerCase()}`,
          sku: item.sku,
          name: item.name,
          category: item.category,
          brand: item.brand,
          model: item.model,
          condition: item.condition,
          tag: item.tag ?? null,
          dimensions: item.dimensions,
          spec: item.spec,
          description: item.description,
          warranty: item.warranty || "Garantia de fábrica",
          stock: item.stock,
          image_url: item.image_url ?? null,
          active: true,
          created_at: iso(17 + idx),
        })),
      ],
      banners: [
        {
          id: "ban-1",
          title: "Fornos combinados com condição especial",
          subtitle:
            "Asse, grelhe e cozinhe no vapor com um só equipamento. 50% no pedido + 50% na entrega.",
          cta_label: "Quero meu forno",
          image_url: "/__l5e/assets-v1/3325014a-a6a3-46ca-a705-6325b58cc1f7/CLM-FC10.jpg",
          link_sku: "CLM-FC10",
          position: 1,
          active: true,
          created_at: iso(20),
        },
        {
          id: "ban-2",
          title: "Padaria completa: batedeiras planetárias",
          subtitle: "Massas leves e produção contínua para padarias e confeitarias.",
          cta_label: "Ver batedeira",
          image_url: "/__l5e/assets-v1/83863402-ac34-44f4-861b-91347f6acb0f/CLM-BP20.jpg",
          link_sku: "CLM-BP20",
          position: 2,
          active: true,
          created_at: iso(21),
        },
        {
          id: "ban-3",
          title: "Fritadeiras industriais a pronta entrega",
          subtitle: "Alta produção para lanchonetes e restaurantes.",
          cta_label: "Ver fritadeira",
          image_url: "/__l5e/assets-v1/b4dfcac3-2f4e-4af0-9dd0-55cde2dc37f3/CLM-FI02.jpg",
          link_sku: "CLM-FI02",
          position: 3,
          active: true,
          created_at: iso(22),
        },
        {
          id: "ban-4",
          title: "Refrigeração profissional inox",
          subtitle: "Conserve seus insumos com segurança e economia de energia.",
          cta_label: "Ver geladeira",
          image_url: "/__l5e/assets-v1/5abb52cc-9ac1-45bc-be10-4c32ba398cad/CLM-GC04.jpg",
          link_sku: "CLM-GC04",
          position: 4,
          active: true,
          created_at: iso(23),
        },
        {
          id: "ban-5",
          title: "Mobiliário inox 304 para sua cozinha",
          subtitle: "Bancadas e mesas em aço inox para cozinhas industriais.",
          cta_label: "Ver bancada",
          image_url: "/__l5e/assets-v1/b565a41f-fc71-4de8-bee0-55056a2c3535/CLM-MI190.jpg",
          link_sku: "CLM-MI190",
          position: 5,
          active: true,
          created_at: iso(24),
        },
      ],
      quote_requests: [],
      proposals: [],
      proposal_events: [],
      profiles: [],
      user_roles: [],
    },
    users: [],
    sequences: {
      quote_protocol: 1,
      proposal_number: 412,
      order_number: 189,
    },
    storage: new Map(),
  };
}

const globalForMock = globalThis as unknown as { __claumaqMockState?: MockStoreState };

export function getMockState(): MockStoreState {
  if (!globalForMock.__claumaqMockState) {
    globalForMock.__claumaqMockState = createInitialState();
  }
  return globalForMock.__claumaqMockState;
}

function encodeBase64Url(input: string): string {
  if (typeof Buffer !== "undefined") {
    return Buffer.from(input, "utf8").toString("base64url");
  }
  const bytes = new TextEncoder().encode(input);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function decodeBase64Url(input: string): string {
  const padded = input.replace(/-/g, "+").replace(/_/g, "/");
  if (typeof Buffer !== "undefined") {
    return Buffer.from(padded, "base64").toString("utf8");
  }
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return new TextDecoder().decode(bytes);
}

export function issueMockToken(user: MockAuthUser): string {
  const header = encodeBase64Url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const payload = encodeBase64Url(
    JSON.stringify({
      sub: user.id,
      email: user.email,
      exp: Math.floor(Date.now() / 1000) + 60 * 60 * 24 * 7,
    }),
  );
  const sig = encodeBase64Url("claumaq-mock-signature");
  return `${header}.${payload}.${sig}`;
}

export function verifyMockToken(token: string): JwtPayload | null {
  const parts = token.split(".");
  if (parts.length !== 3 || !parts[1]) return null;
  try {
    const payload = JSON.parse(decodeBase64Url(parts[1])) as {
      sub?: unknown;
      email?: unknown;
      exp?: unknown;
    };
    if (typeof payload.sub !== "string" || !payload.sub) return null;
    const state = getMockState();
    const user = state.users.find((u) => u.id === payload.sub);
    if (!user) return null;
    const now = Math.floor(Date.now() / 1000);
    return {
      iss: "claumaq-mock",
      sub: user.id,
      aud: "authenticated",
      exp: typeof payload.exp === "number" ? payload.exp : now + 3600,
      iat: now,
      email: user.email,
      phone: "",
      app_metadata: {},
      user_metadata: user.user_metadata,
      role: "authenticated",
      aal: "aal1",
      amr: [{ method: "password", timestamp: now }],
      session_id: `mock-session-${user.id}`,
      is_anonymous: false,
    };
  } catch {
    return null;
  }
}

function pickColumns(row: Record<string, unknown>, columns?: string): Record<string, unknown> {
  if (!columns || columns.trim() === "*") return { ...row };
  const wanted = columns
    .split(",")
    .map((c) => c.trim())
    .filter(Boolean);
  const out: Record<string, unknown> = {};
  for (const key of wanted) {
    if (key in row) out[key] = row[key];
  }
  return out;
}

function matchesFilters(row: Record<string, unknown>, filters?: QueryFilter[]): boolean {
  if (!filters || filters.length === 0) return true;
  return filters.every((f) => row[f.column] === f.value);
}

function applyOrder(
  rows: Record<string, unknown>[],
  orderBy?: QueryOrder[],
): Record<string, unknown>[] {
  if (!orderBy || orderBy.length === 0) return rows;
  const copy = [...rows];
  copy.sort((a, b) => {
    for (const o of orderBy) {
      const av = a[o.column];
      const bv = b[o.column];
      if (av === bv) continue;
      if (av == null) return o.ascending ? -1 : 1;
      if (bv == null) return o.ascending ? 1 : -1;
      const cmp =
        typeof av === "number" && typeof bv === "number"
          ? av - bv
          : String(av).localeCompare(String(bv));
      if (cmp !== 0) return o.ascending ? cmp : -cmp;
    }
    return 0;
  });
  return copy;
}

function finalizeRows(rows: Record<string, unknown>[], payload: QueryPayload): QueryResponse {
  if (payload.head && payload.countMode === "exact") {
    return { data: null, error: null, count: rows.length };
  }
  const projected = rows.map((r) => pickColumns(r, payload.columns));
  if (payload.singleMode === "single") {
    if (projected.length !== 1) {
      return {
        data: null,
        error: { message: "Expected exactly one row", code: "PGRST116" },
      };
    }
    return { data: projected[0] ?? null, error: null };
  }
  if (payload.singleMode === "maybeSingle") {
    if (projected.length > 1) {
      return {
        data: null,
        error: { message: "Expected at most one row", code: "PGRST116" },
      };
    }
    return { data: projected[0] ?? null, error: null };
  }
  return {
    data: projected,
    error: null,
    ...(payload.countMode === "exact" ? { count: projected.length } : {}),
  };
}

function buildRowWithDefaults(
  state: MockStoreState,
  table: TableName,
  raw: Record<string, unknown>,
): { row?: Record<string, unknown>; error?: { message: string; code?: string } } {
  const now = new Date().toISOString();
  if (table === "equipment_categories") {
    const name = String(raw["name"] ?? "");
    const duplicate = state.tables.equipment_categories.some(
      (c) => c.name.toLowerCase() === name.toLowerCase(),
    );
    if (duplicate) return { error: { message: "duplicate key value", code: "23505" } };
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        name,
        created_at: (raw["created_at"] as string | undefined) ?? now,
      },
    };
  }

  if (table === "equipments") {
    const sku = String(raw["sku"] ?? "");
    const duplicate = state.tables.equipments.some((e) => e.sku === sku);
    if (duplicate) return { error: { message: "duplicate key value", code: "23505" } };
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        sku,
        name: String(raw["name"] ?? ""),
        category: String(raw["category"] ?? ""),
        brand: String(raw["brand"] ?? ""),
        model: String(raw["model"] ?? ""),
        condition: String(raw["condition"] ?? "Novo"),
        tag: (raw["tag"] as string | null | undefined) ?? null,
        dimensions: String(raw["dimensions"] ?? ""),
        spec: String(raw["spec"] ?? ""),
        description: String(raw["description"] ?? ""),
        warranty: (raw["warranty"] as string | null | undefined) ?? null,
        stock: Number(raw["stock"] ?? 1),
        image_url: (raw["image_url"] as string | null | undefined) ?? null,
        active: raw["active"] !== undefined ? Boolean(raw["active"]) : true,
        created_at: (raw["created_at"] as string | undefined) ?? now,
      },
    };
  }

  if (table === "banners") {
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        title: String(raw["title"] ?? ""),
        subtitle: String(raw["subtitle"] ?? ""),
        cta_label: String(raw["cta_label"] ?? "Solicitar proposta"),
        image_url: String(raw["image_url"] ?? ""),
        link_sku: (raw["link_sku"] as string | null | undefined) ?? null,
        position: Number(raw["position"] ?? 0),
        active: raw["active"] !== undefined ? Boolean(raw["active"]) : true,
        created_at: (raw["created_at"] as string | undefined) ?? now,
      },
    };
  }

  if (table === "quote_requests") {
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        protocol: state.sequences.quote_protocol++,
        equipment_id: (raw["equipment_id"] as string | null | undefined) ?? null,
        equipment_name: String(raw["equipment_name"] ?? ""),
        customer_name: String(raw["customer_name"] ?? ""),
        whatsapp: String(raw["whatsapp"] ?? ""),
        quantity: Number(raw["quantity"] ?? 1),
        cep: (raw["cep"] as string | null | undefined) ?? null,
        city: (raw["city"] as string | null | undefined) ?? null,
        uf: (raw["uf"] as string | null | undefined) ?? null,
        status: String(raw["status"] ?? "nova"),
        created_at: (raw["created_at"] as string | undefined) ?? now,
      },
    };
  }

  if (table === "proposals") {
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        number: state.sequences.proposal_number++,
        request_id: (raw["request_id"] as string | null | undefined) ?? null,
        equipment_id: (raw["equipment_id"] as string | null | undefined) ?? null,
        seller_id: (raw["seller_id"] as string | null | undefined) ?? null,
        customer_name: String(raw["customer_name"] ?? ""),
        whatsapp: String(raw["whatsapp"] ?? ""),
        address: String(raw["address"] ?? ""),
        cep: String(raw["cep"] ?? ""),
        document: String(raw["document"] ?? ""),
        equipment_name: String(raw["equipment_name"] ?? ""),
        equipment_details: String(raw["equipment_details"] ?? ""),
        quantity: Number(raw["quantity"] ?? 1),
        unit_price: Number(raw["unit_price"] ?? 0),
        carrier: String(raw["carrier"] ?? ""),
        freight_mode: String(raw["freight_mode"] ?? ""),
        freight_value: Number(raw["freight_value"] ?? 0),
        freight_deadline: String(raw["freight_deadline"] ?? ""),
        freight_notes: String(raw["freight_notes"] ?? ""),
        valid_until: String(raw["valid_until"] ?? addDaysIsoDate(8)),
        status: String(raw["status"] ?? "pendente"),
        order_number: (raw["order_number"] as number | null | undefined) ?? null,
        order_stage: (raw["order_stage"] as string | null | undefined) ?? null,
        inst1_method: (raw["inst1_method"] as string | null | undefined) ?? null,
        inst1_paid_at: (raw["inst1_paid_at"] as string | null | undefined) ?? null,
        inst1_receipt: (raw["inst1_receipt"] as string | null | undefined) ?? null,
        inst2_method: (raw["inst2_method"] as string | null | undefined) ?? null,
        inst2_paid_at: (raw["inst2_paid_at"] as string | null | undefined) ?? null,
        inst2_receipt: (raw["inst2_receipt"] as string | null | undefined) ?? null,
        invoice_number: (raw["invoice_number"] as string | null | undefined) ?? null,
        invoice_pdf_url: (raw["invoice_pdf_url"] as string | null | undefined) ?? null,
        invoice_xml_url: (raw["invoice_xml_url"] as string | null | undefined) ?? null,
        invoice_issued_at: (raw["invoice_issued_at"] as string | null | undefined) ?? null,
        created_at: (raw["created_at"] as string | undefined) ?? now,
        updated_at: (raw["updated_at"] as string | undefined) ?? now,
      },
    };
  }

  if (table === "proposal_events") {
    return {
      row: {
        id: (raw["id"] as string | undefined) ?? makeUuid(),
        proposal_id: String(raw["proposal_id"] ?? ""),
        label: String(raw["label"] ?? ""),
        actor: String(raw["actor"] ?? ""),
        created_at: (raw["created_at"] as string | undefined) ?? now,
      },
    };
  }

  return { row: { ...raw } };
}

export function executeMockQuery(payload: QueryPayload): QueryResponse {
  const state = getMockState();
  const tableRows = state.tables[payload.table] as unknown as Record<string, unknown>[];
  if (!tableRows) {
    return { data: null, error: { message: `Unknown table ${String(payload.table)}` } };
  }

  if (payload.operation === "select") {
    let rows = tableRows.filter((r) => matchesFilters(r, payload.filters));
    rows = applyOrder(rows, payload.orderBy);
    if (typeof payload.limitCount === "number") {
      rows = rows.slice(0, payload.limitCount);
    }
    return finalizeRows(rows, payload);
  }

  if (payload.operation === "insert") {
    const items = Array.isArray(payload.values) ? payload.values : [payload.values];
    const inserted: Record<string, unknown>[] = [];
    for (const item of items) {
      const built = buildRowWithDefaults(
        state,
        payload.table,
        (item ?? {}) as Record<string, unknown>,
      );
      if (built.error) return { data: null, error: built.error };
      if (built.row) {
        tableRows.push(built.row);
        inserted.push(built.row);
      }
    }
    if (!payload.returning) return { data: null, error: null };
    return finalizeRows(inserted, payload);
  }

  if (payload.operation === "update") {
    const patch = (payload.values ?? {}) as Record<string, unknown>;
    const updated: Record<string, unknown>[] = [];
    for (const row of tableRows) {
      if (!matchesFilters(row, payload.filters)) continue;
      if (payload.table === "equipment_categories" && typeof patch["name"] === "string") {
        const nextName = patch["name"];
        const dup = state.tables.equipment_categories.some(
          (c) => c.id !== row["id"] && c.name.toLowerCase() === nextName.toLowerCase(),
        );
        if (dup) return { data: null, error: { message: "duplicate key value", code: "23505" } };
      }
      if (payload.table === "equipments" && typeof patch["sku"] === "string") {
        const nextSku = patch["sku"];
        const dup = state.tables.equipments.some((e) => e.id !== row["id"] && e.sku === nextSku);
        if (dup) return { data: null, error: { message: "duplicate key value", code: "23505" } };
      }
      Object.assign(row, patch);
      if (payload.table === "proposals") {
        row["updated_at"] = new Date().toISOString();
        if (row["status"] === "aprovada" && row["order_number"] == null) {
          row["order_number"] = state.sequences.order_number++;
          if (row["order_stage"] == null) row["order_stage"] = "confirmado";
        }
      }
      updated.push(row);
    }
    if (!payload.returning) return { data: null, error: null };
    return finalizeRows(updated, payload);
  }

  if (payload.operation === "delete") {
    const kept: Record<string, unknown>[] = [];
    const deleted: Record<string, unknown>[] = [];
    for (const row of tableRows) {
      if (matchesFilters(row, payload.filters)) deleted.push(row);
      else kept.push(row);
    }
    (state.tables[payload.table] as unknown as Record<string, unknown>[]) = kept;
    if (!payload.returning) return { data: null, error: null };
    return finalizeRows(deleted, payload);
  }

  return { data: null, error: { message: "Unsupported operation" } };
}

export function executeMockRpc(
  fn: string,
  args: Record<string, unknown> = {},
): QueryResponse<boolean> {
  const state = getMockState();
  const userId = String(args["_user_id"] ?? "");
  if (fn === "has_role") {
    const role = String(args["_role"] ?? "");
    const ok = state.tables.user_roles.some((r) => r.user_id === userId && r.role === role);
    return { data: ok, error: null };
  }
  if (fn === "is_staff") {
    const ok = state.tables.user_roles.some((r) => r.user_id === userId);
    return { data: ok, error: null };
  }
  return { data: false, error: { message: `Unknown RPC ${fn}` } };
}

export function createMockAuthUser(params: {
  email: string;
  password: string;
  user_metadata?: { full_name?: string };
}): {
  data: { user: { id: string; email: string; created_at: string } | null };
  error: { message: string; code?: string; status?: number } | null;
} {
  const state = getMockState();
  const email = params.email.trim().toLowerCase();
  if (state.users.some((u) => u.email.toLowerCase() === email)) {
    return {
      data: { user: null },
      error: { message: "User already registered", code: "email_exists", status: 422 },
    };
  }
  if (params.password.length < 8) {
    return {
      data: { user: null },
      error: { message: "Weak password", code: "weak_password", status: 422 },
    };
  }
  const now = new Date().toISOString();
  const id = makeUuid();
  const user: MockAuthUser = {
    id,
    email,
    password: params.password,
    user_metadata: params.user_metadata ?? {},
    created_at: now,
  };
  state.users.push(user);

  const fullName = params.user_metadata?.full_name?.trim() || email.split("@")[0] || "Usuário";
  state.tables.profiles.push({
    id,
    full_name: fullName,
    email,
    created_at: now,
  });

  const hasAdmin = state.tables.user_roles.some((r) => r.role === "admin");
  state.tables.user_roles.push({
    id: makeUuid(),
    user_id: id,
    role: hasAdmin ? "seller" : "admin",
  });

  return {
    data: { user: { id, email, created_at: now } },
    error: null,
  };
}

export function deleteMockAuthUser(userId: string) {
  const state = getMockState();
  state.users = state.users.filter((u) => u.id !== userId);
  state.tables.profiles = state.tables.profiles.filter((p) => p.id !== userId);
  state.tables.user_roles = state.tables.user_roles.filter((r) => r.user_id !== userId);
  return { data: {}, error: null };
}

export function executeMockAuthAction(action: string, payload: Record<string, unknown> = {}) {
  const state = getMockState();

  if (action === "signInWithPassword") {
    const email = String(payload["email"] ?? "")
      .trim()
      .toLowerCase();
    const password = String(payload["password"] ?? "");
    const user = state.users.find(
      (u) => u.email.toLowerCase() === email && u.password === password,
    );
    if (!user) {
      return {
        data: { user: null, session: null },
        error: { message: "Invalid login credentials", code: "invalid_credentials" },
      };
    }
    const token = issueMockToken(user);
    const session = {
      access_token: token,
      token_type: "bearer",
      user: { id: user.id, email: user.email, created_at: user.created_at },
    };
    return { data: { user: session.user, session }, error: null };
  }

  if (action === "getUser") {
    const token = String(payload["token"] ?? "");
    const claims = verifyMockToken(token);
    if (!claims) return { data: { user: null }, error: null };
    const user = state.users.find((u) => u.id === claims.sub);
    if (!user) return { data: { user: null }, error: null };
    return {
      data: { user: { id: user.id, email: user.email, created_at: user.created_at } },
      error: null,
    };
  }

  if (action === "updateUser") {
    const token = String(payload["token"] ?? "");
    const claims = verifyMockToken(token);
    if (!claims) return { data: { user: null }, error: { message: "Invalid token" } };
    const user = state.users.find((u) => u.id === claims.sub);
    if (!user) return { data: { user: null }, error: { message: "User not found" } };
    if (typeof payload["password"] === "string" && payload["password"].length >= 8) {
      user.password = payload["password"];
    }
    return {
      data: { user: { id: user.id, email: user.email, created_at: user.created_at } },
      error: null,
    };
  }

  if (action === "resetPasswordForEmail") {
    return { data: {}, error: null };
  }

  return { data: null, error: { message: `Unknown auth action: ${action}` } };
}
