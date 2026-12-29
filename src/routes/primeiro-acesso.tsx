import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { useServerFn } from "@tanstack/react-start";
import { useState } from "react";
import { ShieldCheck } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { sellerInputSchema } from "@/lib/sellers";
import { createFirstManager, getSetupStatus } from "@/lib/setup.functions";

export const Route = createFileRoute("/primeiro-acesso")({
  head: () => ({
    meta: [
      { title: "Primeiro Acesso do Gestor — CLAUMAQ" },
      { name: "description", content: "Configuração inicial da conta de gestor CLAUMAQ." },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: FirstAccessPage,
});

function FirstAccessPage() {
  const navigate = useNavigate();
  const status = useServerFn(getSetupStatus);
  const create = useServerFn(createFirstManager);
  const { data, isLoading } = useQuery({ queryKey: ["setup-status"], queryFn: () => status() });
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError("");
    const fd = new FormData(e.currentTarget);
    if (fd.get("password") !== fd.get("confirm")) return setError("As senhas não conferem.");
    const parsed = sellerInputSchema.safeParse({
      name: String(fd.get("name") ?? ""),
      email: String(fd.get("email") ?? ""),
      password: String(fd.get("password") ?? ""),
    });
    if (!parsed.success) return setError(parsed.error.issues[0]?.message ?? "Revise os dados.");
    setSaving(true);
    try {
      await create({ data: parsed.data });
      const { error: signInError } = await supabase.auth.signInWithPassword({
        email: parsed.data.email,
        password: parsed.data.password,
      });
      toast.success("Conta de gestor criada.");
      navigate({ to: signInError ? "/auth" : "/painel" });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Não foi possível criar o gestor.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="flex min-h-screen items-center justify-center bg-background p-6">
      <div className="w-full max-w-md rounded-lg border border-border bg-card p-8">
        <ShieldCheck className="mx-auto size-10 text-gold-deep" />
        <h1 className="mt-3 text-center text-2xl font-bold text-primary">
          Primeiro acesso do Gestor
        </h1>
        {isLoading ? (
          <p className="mt-6 text-center text-muted-foreground">Verificando...</p>
        ) : !data?.open ? (
          <div className="mt-4 text-center text-sm text-muted-foreground">
            <p>
              A configuração inicial já foi concluída. Esta página fica bloqueada depois que o
              primeiro gestor é criado.
            </p>
            <Link to="/auth" className="mt-4 inline-block font-bold text-primary hover:underline">
              Ir para o login
            </Link>
          </div>
        ) : (
          <form onSubmit={onSubmit} className="mt-6 space-y-4">
            <p className="text-center text-sm text-muted-foreground">
              Crie a conta principal do painel. Disponível apenas uma vez.
            </p>
            <div className="space-y-1.5">
              <Label htmlFor="name">Nome completo</Label>
              <Input id="name" name="name" required minLength={2} maxLength={100} />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="email">E-mail</Label>
              <Input id="email" name="email" type="email" required autoComplete="email" />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="password">Senha</Label>
              <Input
                id="password"
                name="password"
                type="password"
                required
                minLength={8}
                maxLength={72}
                autoComplete="new-password"
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="confirm">Confirmar senha</Label>
              <Input
                id="confirm"
                name="confirm"
                type="password"
                required
                autoComplete="new-password"
              />
            </div>
            {error && (
              <p
                role="alert"
                className="rounded-md bg-destructive/10 p-3 text-sm font-bold text-destructive"
              >
                {error}
              </p>
            )}
            <Button type="submit" disabled={saving} className="h-11 w-full font-bold">
              {saving ? "Criando..." : "Criar conta de Gestor"}
            </Button>
          </form>
        )}
      </div>
    </div>
  );
}
