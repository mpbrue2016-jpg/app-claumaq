import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { useServerFn } from "@tanstack/react-start";
import { getSetupStatus } from "@/lib/setup.functions";
import { Eye, EyeOff, Lock } from "lucide-react";
import { toast } from "sonner";
import logo from "@/assets/claumaq-logo.png.asset.json";
import { supabase } from "@/integrations/supabase/client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { COMPANY } from "@/lib/claumaq";

export const Route = createFileRoute("/auth")({
  head: () => ({
    meta: [
      { title: "Acesso Administrativo — CLAUMAQ" },
      { name: "description", content: "Acesso restrito à equipe comercial CLAUMAQ." },
      { property: "og:title", content: "Acesso Administrativo — CLAUMAQ" },
      { property: "og:description", content: "Acesso restrito à equipe comercial." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: AuthPage,
});

function AuthPage() {
  const navigate = useNavigate();
  const [show, setShow] = useState(false);
  const [loading, setLoading] = useState(false);
  const [mode, setMode] = useState<"login" | "reset">("login");
  const setupStatus = useServerFn(getSetupStatus);
  const { data: setup } = useQuery({ queryKey: ["setup-status"], queryFn: () => setupStatus() });

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const fd = new FormData(e.currentTarget);
    const email = String(fd.get("email") ?? "").trim();
    setLoading(true);
    if (mode === "reset") {
      const { error } = await supabase.auth.resetPasswordForEmail(email, {
        redirectTo: `${window.location.origin}/redefinir-senha`,
      });
      setLoading(false);
      if (error) toast.error("Não foi possível enviar o e-mail.");
      else toast.success("Enviamos um link de redefinição para seu e-mail.");
      return;
    }
    const { error } = await supabase.auth.signInWithPassword({
      email,
      password: String(fd.get("password") ?? ""),
    });
    setLoading(false);
    if (error) {
      toast.error("E-mail ou senha inválidos.");
      return;
    }
    navigate({ to: "/painel" });
  }

  return (
    <div className="grid min-h-screen lg:grid-cols-2">
      <div className="hidden flex-col justify-between bg-primary p-12 text-primary-foreground lg:flex">
        <span className="text-xs font-bold uppercase tracking-widest text-gold">
          Acesso Restrito • Equipe Comercial
        </span>
        <div>
          <h1 className="text-5xl font-bold leading-tight">Painel do Vendedor</h1>
          <p className="mt-4 max-w-md opacity-85">
            Gerencie solicitações, propostas comerciais, pedidos e recebimentos da CLAUMAQ.
          </p>
        </div>
        <p className="text-xs opacity-70">
          {COMPANY.name} • {COMPANY.city} • CNPJ {COMPANY.cnpj}
        </p>
      </div>
      <div className="flex items-center justify-center bg-background p-6">
        <div className="w-full max-w-sm">
          <img src={logo.url} alt="CLAUMAQ" className="mx-auto h-28 w-auto mix-blend-multiply" />
          <h2 className="mt-4 text-center text-2xl font-bold text-primary">
            {mode === "login" ? "Entrar no Painel" : "Recuperar senha"}
          </h2>
          <p className="mt-1 text-center text-sm text-muted-foreground">
            {mode === "login"
              ? "Entre com suas credenciais corporativas."
              : "Informe seu e-mail para receber o link."}
          </p>
          <form onSubmit={onSubmit} className="mt-6 space-y-4">
            <div className="space-y-1.5">
              <Label htmlFor="email">E-mail corporativo</Label>
              <Input id="email" name="email" type="email" required autoComplete="email" />
            </div>
            {mode === "login" && (
              <div className="space-y-1.5">
                <Label htmlFor="password">Senha de acesso</Label>
                <div className="relative">
                  <Input
                    id="password"
                    name="password"
                    type={show ? "text" : "password"}
                    required
                    autoComplete="current-password"
                  />
                  <button
                    type="button"
                    onClick={() => setShow(!show)}
                    aria-label="Mostrar senha"
                    className="absolute right-2 top-1/2 -translate-y-1/2 text-muted-foreground"
                  >
                    {show ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
                  </button>
                </div>
              </div>
            )}
            <Button type="submit" disabled={loading} className="h-11 w-full font-bold">
              <Lock />{" "}
              {loading ? "Aguarde..." : mode === "login" ? "Entrar no Painel" : "Enviar link"}
            </Button>
          </form>
          <button
            onClick={() => setMode(mode === "login" ? "reset" : "login")}
            className="mt-3 w-full text-center text-sm font-bold text-gold-deep hover:underline"
          >
            {mode === "login" ? "Esqueci minha senha" : "Voltar ao login"}
          </button>
          {setup?.open && (
            <Link
              to="/primeiro-acesso"
              className="mt-6 block rounded-md border border-gold bg-gold-container p-3 text-center text-sm font-bold text-gold-deep"
            >
              Nenhum gestor cadastrado ainda — criar primeiro acesso
            </Link>
          )}
          <p className="mt-8 rounded-md bg-muted p-3 text-center text-xs text-muted-foreground">
            Compradores não precisam de login ou cadastro para solicitar propostas.
          </p>
          <Link
            to="/"
            className="mt-4 block text-center text-sm font-bold text-primary hover:underline"
          >
            ← Ir para a Loja Virtual Pública
          </Link>
        </div>
      </div>
    </div>
  );
}
