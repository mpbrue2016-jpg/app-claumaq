import { createFileRoute, Link, Outlet, useNavigate } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import {
  BarChart3,
  ChefHat,
  FileText,
  LayoutDashboard,
  LogOut,
  Megaphone,
  Menu,
  Store,
  Tags,
  Users,
  X,
} from "lucide-react";
import { useEffect, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { meQuery } from "@/lib/panel";
import { ensureRhinoCatalogSynced } from "@/lib/rhino-catalog-sync";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel")({
  head: () => ({
    meta: [{ title: "Painel do Vendedor — CLAUMAQ" }, { name: "robots", content: "noindex" }],
  }),
  component: PanelLayout,
});

const NAV = [
  {
    to: "/painel",
    label: "Visão Geral & Solicitações",
    icon: LayoutDashboard,
    exact: true,
    adminOnly: false,
  },
  {
    to: "/painel/propostas",
    label: "Propostas & Pedidos",
    icon: FileText,
    exact: false,
    adminOnly: false,
  },
  {
    to: "/painel/equipamentos",
    label: "Cadastro de Equipamentos",
    icon: ChefHat,
    exact: false,
    adminOnly: false,
  },
  { to: "/painel/categorias", label: "Categorias", icon: Tags, exact: false, adminOnly: false },
  {
    to: "/painel/anuncios",
    label: "Anúncios da Home",
    icon: Megaphone,
    exact: false,
    adminOnly: false,
  },
  {
    to: "/painel/gestao",
    label: "Gestão Comercial",
    icon: BarChart3,
    exact: false,
    adminOnly: false,
  },
  { to: "/painel/vendedores", label: "Vendedores", icon: Users, exact: false, adminOnly: true },
] as const;

function PanelLayout() {
  const { data: me, isLoading } = useQuery(meQuery());
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [open, setOpen] = useState(false);

  useEffect(() => {
    if (!me || me.roles.length === 0) return;
    void ensureRhinoCatalogSynced().then((changed) => {
      if (!changed) return;
      void qc.invalidateQueries({ queryKey: ["equipments"] });
      void qc.invalidateQueries({ queryKey: ["categories"] });
    });
  }, [me, qc]);

  async function signOut() {
    await qc.cancelQueries();
    qc.clear();
    await supabase.auth.signOut();
    navigate({ to: "/auth", replace: true });
  }

  if (isLoading) return <div className="p-10 text-muted-foreground">Carregando painel...</div>;
  if (!me || me.roles.length === 0)
    return (
      <div className="flex min-h-screen flex-col items-center justify-center gap-4 p-6 text-center">
        <p className="font-serif text-2xl text-primary">
          Sua conta ainda não tem acesso ao painel.
        </p>
        <p className="text-muted-foreground">Peça ao gestor para liberar seu acesso de vendedor.</p>
        <Button variant="outline" onClick={signOut}>
          Sair
        </Button>
      </div>
    );

  const initials = me.name
    .split(" ")
    .map((s) => s[0])
    .slice(0, 2)
    .join("")
    .toUpperCase();
  const role = me.roles.includes("admin") ? "Gestor" : "Vendedor";

  return (
    <div className="min-h-screen bg-background lg:grid lg:grid-cols-[264px_minmax(0,1fr)]">
      <aside
        className={`no-print fixed inset-y-0 left-0 z-50 flex w-66 flex-col bg-sidebar text-sidebar-foreground transition-transform lg:sticky lg:top-0 lg:h-screen lg:translate-x-0 ${open ? "translate-x-0" : "-translate-x-full"}`}
      >
        <div className="flex items-center justify-between border-b border-sidebar-border px-5 py-5">
          <div>
            <p className="font-serif text-2xl font-bold text-primary-foreground">
              CLAU<span className="text-gold">MAQ</span>
            </p>
            <p className="text-xs uppercase tracking-widest opacity-70">Painel Comercial</p>
          </div>
          <button className="lg:hidden" onClick={() => setOpen(false)} aria-label="Fechar menu">
            <X />
          </button>
        </div>
        <nav className="flex-1 space-y-1 p-3">
          {NAV.filter((n) => !n.adminOnly || role === "Gestor").map((n) => (
            <Link
              key={n.to}
              to={n.to}
              activeOptions={{ exact: n.exact }}
              onClick={() => setOpen(false)}
              className="flex items-center gap-3 rounded-md px-3 py-2.5 text-sm font-bold opacity-80 transition hover:bg-sidebar-accent hover:opacity-100 data-[status=active]:bg-sidebar-primary data-[status=active]:text-sidebar-primary-foreground data-[status=active]:opacity-100"
            >
              <n.icon className="size-4" /> {n.label}
            </Link>
          ))}
        </nav>
        <div className="border-t border-sidebar-border p-4">
          <div className="flex items-center gap-3">
            <span className="flex size-9 items-center justify-center rounded-full bg-gold font-bold text-primary">
              {initials}
            </span>
            <div className="min-w-0">
              <p className="truncate text-sm font-bold">{me.name}</p>
              <p className="text-xs opacity-70">{role} • Osasco/SP</p>
            </div>
          </div>
          <div className="mt-3 grid grid-cols-2 gap-2">
            <Link
              to="/"
              className="flex items-center justify-center gap-1 rounded-md border border-sidebar-border py-2 text-xs font-bold hover:bg-sidebar-accent"
            >
              <Store className="size-3.5" /> Loja
            </Link>
            <button
              onClick={signOut}
              className="flex items-center justify-center gap-1 rounded-md border border-sidebar-border py-2 text-xs font-bold hover:bg-sidebar-accent"
            >
              <LogOut className="size-3.5" /> Sair
            </button>
          </div>
        </div>
      </aside>
      {open && (
        <div
          className="fixed inset-0 z-40 bg-foreground/40 lg:hidden"
          onClick={() => setOpen(false)}
        />
      )}
      <div className="min-w-0">
        <div className="no-print flex items-center gap-3 border-b border-border bg-card px-4 py-3 lg:hidden">
          <button onClick={() => setOpen(true)} aria-label="Abrir menu">
            <Menu />
          </button>
          <p className="font-serif font-bold text-primary">Painel CLAUMAQ</p>
        </div>
        <Outlet />
      </div>
    </div>
  );
}
