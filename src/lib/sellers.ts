import { z } from "zod";
import type { Enums } from "@/integrations/supabase/types";

export type TeamRole = Enums<"app_role">;

export type TeamMember = {
  id: string;
  name: string;
  email: string;
  role: TeamRole | null;
  createdAt: string;
};

export const sellerInputSchema = z.object({
  name: z
    .string()
    .trim()
    .min(2, "Informe o nome completo do vendedor.")
    .max(100, "Use no máximo 100 caracteres no nome."),
  email: z
    .string()
    .trim()
    .toLowerCase()
    .email("Informe um e-mail válido.")
    .max(254, "Use no máximo 254 caracteres no e-mail."),
  password: z
    .string()
    .min(8, "A senha temporária deve ter pelo menos 8 caracteres.")
    .max(72, "A senha temporária deve ter no máximo 72 caracteres."),
});

export type SellerInput = z.infer<typeof sellerInputSchema>;

export function canManageSellers(roles: readonly TeamRole[]) {
  return roles.includes("admin");
}
