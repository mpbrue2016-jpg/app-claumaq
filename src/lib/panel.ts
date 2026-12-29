import { queryOptions } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import type { Tables } from "@/integrations/supabase/types";

export type QuoteRequest = Tables<"quote_requests">;
export type Proposal = Tables<"proposals">;
export type ProposalEvent = Tables<"proposal_events">;

export const meQuery = () =>
  queryOptions({
    queryKey: ["me"],
    queryFn: async () => {
      const { data: u } = await supabase.auth.getUser();
      if (!u.user) return null;
      const [{ data: roles }, { data: profile }] = await Promise.all([
        supabase.from("user_roles").select("role").eq("user_id", u.user.id),
        supabase.from("profiles").select("full_name,email").eq("id", u.user.id).maybeSingle(),
      ]);
      return {
        id: u.user.id,
        email: u.user.email ?? "",
        name: profile?.full_name || u.user.email || "Vendedor",
        roles: (roles ?? []).map((r) => r.role),
      };
    },
  });

export const requestsQuery = () =>
  queryOptions({
    queryKey: ["requests"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("quote_requests")
        .select("*")
        .order("created_at", { ascending: false })
        .limit(500);
      if (error) throw error;
      return data;
    },
  });

export const proposalsQuery = () =>
  queryOptions({
    queryKey: ["proposals"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("proposals")
        .select("*")
        .order("created_at", { ascending: false })
        .limit(1000);
      if (error) throw error;
      return data;
    },
  });

export const proposalQuery = (id: string) =>
  queryOptions({
    queryKey: ["proposals", id],
    queryFn: async () => {
      const [{ data, error }, { data: events }] = await Promise.all([
        supabase.from("proposals").select("*").eq("id", id).maybeSingle(),
        supabase.from("proposal_events").select("*").eq("proposal_id", id).order("created_at"),
      ]);
      if (error) throw error;
      return { proposal: data, events: events ?? [] };
    },
  });

export const allEquipmentsQuery = () =>
  queryOptions({
    queryKey: ["equipments", "all"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipments")
        .select("*")
        .order("created_at", { ascending: false });
      if (error) throw error;
      const {
        SEEDED_CATALOG_PRODUCTS,
        enrichRhinoEquipmentImages,
        hasRhinoCatalogSynced,
        toCatalogEquipmentRow,
      } = await import("@/lib/rhino-catalog-sync");
      const rows = enrichRhinoEquipmentImages(data ?? []);
      if (hasRhinoCatalogSynced()) return rows;

      const skus = new Set(rows.map((r) => r.sku.toUpperCase()));
      const extras = SEEDED_CATALOG_PRODUCTS.flatMap((item, idx) =>
        skus.has(item.sku.toUpperCase()) ? [] : [toCatalogEquipmentRow(item, idx)],
      );
      return [...extras, ...rows];
    },
  });

export async function logEvent(proposalId: string, label: string, actor: string) {
  await supabase.from("proposal_events").insert({ proposal_id: proposalId, label, actor });
}

/** Turns a store request into a draft proposal and returns its id. */
export async function createProposalFromRequest(r: QuoteRequest, sellerId: string, actor: string) {
  const { data: eq } = r.equipment_id
    ? await supabase
        .from("equipments")
        .select("brand,model,condition,warranty")
        .eq("id", r.equipment_id)
        .maybeSingle()
    : { data: null };
  const { data, error } = await supabase
    .from("proposals")
    .insert({
      request_id: r.id,
      equipment_id: r.equipment_id,
      seller_id: sellerId,
      customer_name: r.customer_name,
      whatsapp: r.whatsapp,
      address: [r.city, r.uf].filter(Boolean).join(" / "),
      cep: r.cep ?? "",
      equipment_name: r.equipment_name,
      equipment_details: eq
        ? `${eq.brand} • Modelo ${eq.model} • Condição: ${eq.condition}${eq.warranty ? ` (${eq.warranty})` : ""}`
        : "",
      quantity: r.quantity,
    })
    .select("id")
    .single();
  if (error) throw error;
  await supabase.from("quote_requests").update({ status: "proposta" }).eq("id", r.id);
  await supabase.from("proposal_events").insert([
    {
      proposal_id: data.id,
      label: "Solicitação recebida pela loja",
      actor: "Loja Virtual",
      created_at: r.created_at,
    },
    { proposal_id: data.id, label: "Proposta criada", actor },
  ]);
  return data.id;
}
