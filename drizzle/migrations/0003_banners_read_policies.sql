DROP POLICY "Public read active banners" ON public.banners;
CREATE POLICY "Anon read active banners" ON public.banners FOR SELECT TO anon USING (active);
CREATE POLICY "Auth read banners" ON public.banners FOR SELECT TO authenticated USING (active OR (select public.is_staff((select auth.uid()))));