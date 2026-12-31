import { supabase } from "@/integrations/supabase/client";

/** Sends a photo to the private bucket and returns its long-lived signed URL. */
export async function uploadEquipmentPhoto(file: File): Promise<string> {
  const ext = file.name.split(".").pop()?.toLowerCase() || "jpg";
  const path = `${crypto.randomUUID()}.${ext}`;
  const up = await supabase.storage
    .from("equipment-photos")
    .upload(path, file, { contentType: file.type });
  if (up.error) throw new Error("Não foi possível enviar a foto.");
  const { data, error } = await supabase.storage
    .from("equipment-photos")
    .createSignedUrl(path, 60 * 60 * 24 * 365 * 10);
  if (error || !data) throw new Error("Não foi possível gerar o link da foto.");
  return data.signedUrl;
}
