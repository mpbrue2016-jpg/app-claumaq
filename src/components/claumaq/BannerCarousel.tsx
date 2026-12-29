import { Link } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { ChevronLeft, ChevronRight, Pause, Play } from "lucide-react";
import type { Banner } from "@/lib/banners";

export function BannerCarousel({ banners }: { banners: Banner[] }) {
  const [index, setIndex] = useState(0);
  const [playing, setPlaying] = useState(false);
  const n = banners.length;

  useEffect(() => {
    setPlaying(!window.matchMedia("(prefers-reduced-motion: reduce)").matches);
  }, []);
  useEffect(() => {
    if (!playing || n < 2) return;
    const id = setInterval(() => setIndex((i) => (i + 1) % n), 6000);
    return () => clearInterval(id);
  }, [playing, n]);

  if (n === 0) return null;
  const go = (i: number) => {
    setPlaying(false);
    setIndex((i + n) % n);
  };

  return (
    <section
      aria-label="Anúncios"
      aria-roledescription="carrossel"
      className="relative overflow-hidden bg-primary text-primary-foreground"
    >
      <div className="relative h-[340px] md:h-[420px]">
        {banners.map((b, i) => (
          <div
            key={b.id}
            aria-hidden={i !== index}
            className={`absolute inset-0 transition-opacity duration-700 ${i === index ? "opacity-100" : "pointer-events-none opacity-0"}`}
          >
            {b.image_url && (
              <img
                src={b.image_url}
                alt=""
                className="absolute inset-0 h-full w-full object-cover"
                loading={i === 0 ? "eager" : "lazy"}
              />
            )}
            <div className="absolute inset-0 bg-linear-to-r from-primary via-primary/85 to-primary/20" />
            <div className="relative mx-auto flex h-full max-w-7xl flex-col justify-center px-4 md:px-6">
              <span className="w-fit rounded-full bg-gold/20 px-3 py-1 text-xs font-bold text-gold">
                Anúncio CLAUMAQ
              </span>
              <h2 className="mt-3 max-w-xl text-3xl font-bold leading-tight md:text-5xl">
                {b.title}
              </h2>
              {b.subtitle && <p className="mt-3 max-w-lg text-base opacity-85">{b.subtitle}</p>}
              {b.link_sku ? (
                <Link
                  to="/equipamento/$sku"
                  params={{ sku: b.link_sku }}
                  tabIndex={i === index ? 0 : -1}
                  className="mt-6 w-fit rounded-md bg-gold px-5 py-3 text-sm font-bold text-primary hover:opacity-90"
                >
                  {b.cta_label}
                </Link>
              ) : (
                <a
                  href="#catalogo"
                  tabIndex={i === index ? 0 : -1}
                  className="mt-6 w-fit rounded-md bg-gold px-5 py-3 text-sm font-bold text-primary hover:opacity-90"
                >
                  {b.cta_label}
                </a>
              )}
            </div>
          </div>
        ))}
      </div>
      {n > 1 && (
        <div className="absolute bottom-4 left-1/2 flex -translate-x-1/2 items-center gap-2 rounded-full bg-navy-deep/70 px-3 py-1.5">
          <button
            type="button"
            aria-label="Anúncio anterior"
            onClick={() => go(index - 1)}
            className="p-1"
          >
            <ChevronLeft className="size-4" />
          </button>
          {banners.map((b, i) => (
            <button
              key={b.id}
              type="button"
              aria-label={`Ir para anúncio ${i + 1}`}
              aria-current={i === index}
              onClick={() => go(i)}
              className={`h-2 rounded-full transition-all ${i === index ? "w-6 bg-gold" : "w-2 bg-primary-foreground/60"}`}
            />
          ))}
          <button
            type="button"
            aria-label="Próximo anúncio"
            onClick={() => go(index + 1)}
            className="p-1"
          >
            <ChevronRight className="size-4" />
          </button>
          <button
            type="button"
            aria-label={playing ? "Pausar anúncios" : "Reproduzir anúncios"}
            onClick={() => setPlaying((p) => !p)}
            className="p-1"
          >
            {playing ? <Pause className="size-4" /> : <Play className="size-4" />}
          </button>
        </div>
      )}
    </section>
  );
}
