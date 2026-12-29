import { queryOptions } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import type { Tables } from "@/integrations/supabase/types";

export type Banner = Tables<"banners">;

/** Active banners in display order (store home). */
export const activeBannersQuery = () =>
  queryOptions({
    queryKey: ["banners", "active"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("banners")
        .select("*")
        .eq("active", true)
        .order("position");
      if (error) throw error;
      return data;
    },
  });

export const allBannersQuery = () =>
  queryOptions({
    queryKey: ["banners", "all"],
    queryFn: async () => {
      const { data, error } = await supabase.from("banners").select("*").order("position");
      if (error) throw error;
      return data;
    },
  });

/** Uploads an ad image to the private photos bucket and returns a 10-year signed URL. */
export async function uploadBannerImage(file: File): Promise<string> {
  if (!file.type.startsWith("image/")) throw new Error("Escolha um arquivo de imagem.");
  if (file.size > 5 * 1024 * 1024) throw new Error("A imagem deve ter até 5 MB.");
  const ext = file.name.split(".").pop()?.toLowerCase() || "jpg";
  const path = `banners/${crypto.randomUUID()}.${ext}`;
  const up = await supabase.storage
    .from("equipment-photos")
    .upload(path, file, { contentType: file.type });
  if (up.error) throw new Error("Não foi possível enviar a imagem.");
  const { data, error } = await supabase.storage
    .from("equipment-photos")
    .createSignedUrl(path, 60 * 60 * 24 * 365 * 10);
  if (error || !data) throw new Error("Não foi possível gerar o link da imagem.");
  return data.signedUrl;
}
