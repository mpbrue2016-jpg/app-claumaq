CREATE TABLE public.banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  subtitle text NOT NULL DEFAULT '',
  cta_label text NOT NULL DEFAULT 'Solicitar proposta',
  image_url text NOT NULL DEFAULT '',
  link_sku text,
  position int NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.banners TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.banners TO authenticated;
GRANT ALL ON public.banners TO service_role;
ALTER TABLE public.banners ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read active banners" ON public.banners FOR SELECT USING (active OR public.is_staff(auth.uid()));
CREATE POLICY "Staff insert banners" ON public.banners FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "Staff update banners" ON public.banners FOR UPDATE TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));
CREATE POLICY "Staff delete banners" ON public.banners FOR DELETE TO authenticated USING (public.is_staff(auth.uid()));
INSERT INTO public.banners (title, subtitle, cta_label, image_url, link_sku, position) VALUES
('Fornos combinados com condição especial','Asse, grelhe e cozinhe no vapor com um só equipamento. 50% no pedido + 50% na entrega.','Quero meu forno','/__l5e/assets-v1/3325014a-a6a3-46ca-a705-6325b58cc1f7/CLM-FC10.jpg','CLM-FC10',1),
('Padaria completa: batedeiras planetárias','Massas leves e produção contínua para padarias e confeitarias.','Ver batedeira','/__l5e/assets-v1/83863402-ac34-44f4-861b-91347f6acb0f/CLM-BP20.jpg','CLM-BP20',2),
('Fritadeiras industriais a pronta entrega','Alta produção para lanchonetes e restaurantes.','Ver fritadeira','/__l5e/assets-v1/b4dfcac3-2f4e-4af0-9dd0-55cde2dc37f3/CLM-FI02.jpg','CLM-FI02',3),
('Refrigeração profissional inox','Conserve seus insumos com segurança e economia de energia.','Ver geladeira','/__l5e/assets-v1/5abb52cc-9ac1-45bc-be10-4c32ba398cad/CLM-GC04.jpg','CLM-GC04',4),
('Mobiliário inox 304 para sua cozinha','Bancadas e mesas em aço inox para cozinhas industriais.','Ver bancada','/__l5e/assets-v1/b565a41f-fc71-4de8-bee0-55056a2c3535/CLM-MI190.jpg','CLM-MI190',5);