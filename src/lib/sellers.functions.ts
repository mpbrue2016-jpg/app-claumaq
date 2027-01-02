import { createServerFn } from "@tanstack/react-start";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";
import { sellerInputSchema, type SellerInput, type TeamMember, type TeamRole } from "@/lib/sellers";

export const getTeamMembers = createServerFn({ method: "GET" })
  .middleware([requireSupabaseAuth])
  .handler(async ({ context }): Promise<TeamMember[]> => {
    const { data: isAdmin, error: roleError } = await context.supabase.rpc("has_role", {
      _user_id: context.userId,
      _role: "admin",
    });
    if (roleError || !isAdmin) throw new Error("Apenas gestores podem consultar a equipe.");

    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const [profilesResult, rolesResult] = await Promise.all([
      supabaseAdmin
        .from("profiles")
        .select("id,full_name,email,created_at")
        .order("created_at", { ascending: false })
        .limit(200),
      supabaseAdmin.from("user_roles").select("user_id,role").limit(1000),
    ]);
    if (profilesResult.error || rolesResult.error)
      throw new Error("Não foi possível carregar a equipe.");

    const roles = new Map<string, TeamRole>();
    for (const row of rolesResult.data ?? []) roles.set(row.user_id, row.role);

    return (profilesResult.data ?? []).map((profile) => ({
      id: profile.id,
      name: profile.full_name || "Integrante sem nome",
      email: profile.email || "E-mail não informado",
      role: roles.get(profile.id) ?? null,
      createdAt: profile.created_at,
    }));
  });

export const createSellerAccount = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input: SellerInput) => sellerInputSchema.parse(input))
  .handler(async ({ data, context }): Promise<TeamMember> => {
    const { data: isAdmin, error: roleError } = await context.supabase.rpc("has_role", {
      _user_id: context.userId,
      _role: "admin",
    });
    if (roleError || !isAdmin) throw new Error("Apenas gestores podem cadastrar vendedores.");

    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { data: created, error } = await supabaseAdmin.auth.admin.createUser({
      email: data.email,
      password: data.password,
      email_confirm: true,
      user_metadata: { full_name: data.name },
    });

    if (error || !created.user) {
      if (error?.code === "email_exists" || error?.message.toLowerCase().includes("already")) {
        throw new Error(
          "Este e-mail já está cadastrado. Use outro e-mail ou recupere o acesso existente.",
        );
      }
      if (error?.code === "weak_password") {
        throw new Error(
          "A senha foi considerada fraca. Combine letras maiúsculas e minúsculas, números e símbolos sem usar nomes ou sequências previsíveis.",
        );
      }
      console.error("Seller account creation failed", { code: error?.code, status: error?.status });
      throw new Error("Não foi possível cadastrar o vendedor. Revise os dados e tente novamente.");
    }

    // O banco só dá papel automático à primeira conta; o vendedor recebe o dele aqui.
    const { data: existing } = await supabaseAdmin
      .from("user_roles")
      .select("user_id")
      .eq("user_id", created.user.id);
    if (!existing?.length) {
      const { error: insertError } = await supabaseAdmin
        .from("user_roles")
        .insert({ user_id: created.user.id, role: "seller" });
      if (insertError) {
        await supabaseAdmin.auth.admin.deleteUser(created.user.id);
        throw new Error("Não foi possível liberar o acesso do vendedor. Tente novamente.");
      }
    }

    return {
      id: created.user.id,
      name: data.name,
      email: created.user.email ?? data.email,
      role: "seller",
      createdAt: created.user.created_at,
    };
  });
