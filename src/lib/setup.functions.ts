import { createServerFn } from "@tanstack/react-start";
import { sellerInputSchema, type SellerInput } from "@/lib/sellers";

async function hasAnyStaff() {
  const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
  const { count, error } = await supabaseAdmin
    .from("user_roles")
    .select("user_id", { count: "exact", head: true });
  if (error) throw new Error("Não foi possível verificar a configuração inicial.");
  return (count ?? 0) > 0;
}

export const getSetupStatus = createServerFn({ method: "GET" }).handler(async () => ({
  open: !(await hasAnyStaff()),
}));

export const createFirstManager = createServerFn({ method: "POST" })
  .inputValidator((input: SellerInput) => sellerInputSchema.parse(input))
  .handler(async ({ data }) => {
    if (await hasAnyStaff())
      throw new Error("O primeiro gestor já foi cadastrado. Entre pelo login do painel.");
    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { data: created, error } = await supabaseAdmin.auth.admin.createUser({
      email: data.email,
      password: data.password,
      email_confirm: true,
      user_metadata: { full_name: data.name },
    });
    if (error || !created.user) {
      if (error?.code === "weak_password")
        throw new Error("A senha foi considerada fraca. Combine letras, números e símbolos.");
      if (error?.code === "email_exists") throw new Error("Este e-mail já está cadastrado.");
      console.error("First manager creation failed", { code: error?.code });
      throw new Error("Não foi possível criar o gestor. Tente novamente.");
    }
    const { data: role } = await supabaseAdmin
      .from("user_roles")
      .select("role")
      .eq("user_id", created.user.id)
      .maybeSingle();
    if (role?.role !== "admin") {
      await supabaseAdmin.auth.admin.deleteUser(created.user.id);
      throw new Error("O primeiro gestor já foi cadastrado. Entre pelo login do painel.");
    }
    return { email: created.user.email ?? data.email };
  });
