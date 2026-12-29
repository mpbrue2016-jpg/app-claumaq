import { Link } from "@tanstack/react-router";
import { MapPin, Phone, ShieldCheck, MessageCircle } from "lucide-react";
import logo from "@/assets/claumaq-logo.png.asset.json";
import { COMPANY, companyWhatsappLink } from "@/lib/claumaq";

export function StoreHeader({ children }: { children?: React.ReactNode }) {
  return (
    <header className="sticky top-0 z-40 border-b border-border bg-card/95 backdrop-blur-md">
      <div className="bg-primary text-primary-foreground">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-2 px-4 py-1.5 text-xs md:px-6">
          <span className="flex items-center gap-1.5">
            <MapPin className="size-3.5 text-gold" /> {COMPANY.city} — Atendimento para todo o
            Brasil
          </span>
          <span className="hidden items-center gap-1.5 sm:flex">
            <Phone className="size-3.5 text-gold" /> {COMPANY.whatsapp} • {COMPANY.phone}
          </span>
          <span className="flex items-center gap-3">
            <span className="hidden font-bold text-gold md:inline">Orçamento sem cadastro</span>
            <Link
              to="/painel"
              className="flex items-center gap-1 underline-offset-2 hover:underline"
            >
              <ShieldCheck className="size-3.5" /> Painel do Vendedor
            </Link>
          </span>
        </div>
      </div>
      <div className="mx-auto flex max-w-7xl items-center gap-4 px-4 py-3 md:px-6">
        <Link to="/" className="shrink-0">
          <img
            src={logo.url}
            alt="CLAUMAQ Equipamentos"
            className="h-14 w-auto object-contain mix-blend-multiply"
            width={56}
            height={56}
          />
        </Link>
        <div className="min-w-0 flex-1">{children}</div>
        <a
          href={companyWhatsappLink(
            "Olá! Vim pela loja virtual da CLAUMAQ e gostaria de atendimento.",
          )}
          target="_blank"
          rel="noreferrer"
          className="hidden shrink-0 items-center gap-2 rounded-md bg-whatsapp px-4 py-2.5 text-sm font-bold text-whatsapp-foreground transition-opacity hover:opacity-90 md:inline-flex"
        >
          <MessageCircle className="size-4" /> Falar no WhatsApp
        </a>
      </div>
    </header>
  );
}

export function StoreFooter() {
  return (
    <footer className="mt-16 bg-navy-deep text-sidebar-foreground">
      <div className="mx-auto grid max-w-7xl gap-8 px-4 py-12 md:grid-cols-3 md:px-6">
        <div>
          <p className="font-serif text-xl font-bold text-primary-foreground">{COMPANY.name}</p>
          <p className="mt-2 text-sm opacity-80">
            Especialistas em equipamentos novos e usados revisados para gastronomia, padarias,
            açougues e cozinhas industriais.
          </p>
        </div>
        <div className="text-sm">
          <p className="mb-2 font-bold text-gold">Atendimento Comercial</p>
          <p>WhatsApp: {COMPANY.whatsapp}</p>
          <p>Fixo: {COMPANY.phone}</p>
          <p>{COMPANY.city}</p>
        </div>
        <div className="text-sm">
          <p className="mb-2 font-bold text-gold">Condições Comerciais</p>
          <p>• Pagamento: 50% pedido + 50% entrega</p>
          <p>• Formas: PIX, Cartão de Crédito ou Débito</p>
          <p>• Frete: negociado à parte por conta do comprador</p>
        </div>
      </div>
      <div className="border-t border-sidebar-border py-4 text-center text-xs opacity-70">
        {COMPANY.name} • {COMPANY.city} • CNPJ {COMPANY.cnpj}
      </div>
    </footer>
  );
}
