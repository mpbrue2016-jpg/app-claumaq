import { createFileRoute } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useServerFn } from "@tanstack/react-start";
import { Eye, EyeOff, KeyRound, Mail, ShieldCheck, UserPlus, Users } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { Badge } from "@/components/claumaq/StatusBadge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { formatDateTime } from "@/lib/claumaq";
import { meQuery } from "@/lib/panel";
import { canManageSellers, sellerInputSchema } from "@/lib/sellers";
import { createSellerAccount, getTeamMembers } from "@/lib/sellers.functions";

export const Route = createFileRoute("/_authenticated/painel/vendedores")({
  head: () => ({
    meta: [
      { title: "Cadastro de Vendedores — CLAUMAQ" },
      {
        name: "description",
        content: "Cadastro e gestão dos acessos da equipe comercial CLAUMAQ.",
      },
      { property: "og:title", content: "Cadastro de Vendedores — CLAUMAQ" },
      {
        property: "og:description",
        content: "Área restrita para gestão da equipe comercial CLAUMAQ.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: SellersPage,
});

function SellersPage() {
  const { data: me, isLoading: meLoading } = useQuery(meQuery());
  const isAdmin = canManageSellers(me?.roles ?? []);
  const fetchTeam = useServerFn(getTeamMembers);
  const createSeller = useServerFn(createSellerAccount);
  const qc = useQueryClient();
  const formRef = useRef<HTMLFormElement>(null);
  const [saving, setSaving] = useState(false);
  const [showPassword, setShowPassword] = useState(false);
  const [formError, setFormError] = useState("");
  const {
    data: team = [],
    isLoading: teamLoading,
    error: teamError,
  } = useQuery({
    queryKey: ["team-members"],
    queryFn: () => fetchTeam(),
    enabled: isAdmin,
  });

  async function onSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setFormError("");
    const form = new FormData(event.currentTarget);
    const parsed = sellerInputSchema.safeParse({
      name: String(form.get("name") ?? ""),
      email: String(form.get("email") ?? ""),
      password: String(form.get("password") ?? ""),
    });
    if (!parsed.success) {
      setFormError(parsed.error.issues[0]?.message ?? "Revise os dados informados.");
      return;
    }

    setSaving(true);
    try {
      const seller = await createSeller({ data: parsed.data });
      formRef.current?.reset();
      setShowPassword(false);
      await qc.invalidateQueries({ queryKey: ["team-members"] });
      toast.success(`${seller.name} foi cadastrado e já pode acessar o painel.`);
    } catch (error) {
      setFormError(
        error instanceof Error ? error.message : "Não foi possível cadastrar o vendedor.",
      );
    } finally {
      setSaving(false);
    }
  }

  if (meLoading)
    return <div className="p-10 text-muted-foreground">Carregando cadastro da equipe...</div>;

  if (!isAdmin) {
    return (
      <>
        <PageHeader title="Cadastro de Vendedores" subtitle="Área exclusiva da gestão comercial" />
        <div className="p-6">
          <div className="max-w-2xl rounded-lg border border-border bg-card p-8 text-center">
            <ShieldCheck className="mx-auto size-10 text-gold-deep" />
            <h2 className="mt-4 font-serif text-2xl font-bold text-primary">
              Acesso permitido apenas ao gestor
            </h2>
            <p className="mt-2 text-sm text-muted-foreground">
              Seu acesso de vendedor continua liberado para solicitações, propostas, pedidos e
              equipamentos.
            </p>
          </div>
        </div>
      </>
    );
  }

  const sellers = team.filter((member) => member.role === "seller").length;

  return (
    <>
      <PageHeader
        title="Cadastro de Vendedores"
        subtitle="Crie acessos para a equipe e acompanhe quem pode usar o painel"
      />
      <div className="grid gap-6 p-6 xl:grid-cols-[380px_minmax(0,1fr)]">
        <section className="h-fit rounded-lg border border-border bg-card">
          <div className="border-b border-border p-5">
            <div className="flex items-center gap-3">
              <span className="flex size-10 items-center justify-center rounded-md bg-gold-container text-gold-deep">
                <UserPlus className="size-5" />
              </span>
              <div>
                <h2 className="font-serif text-xl font-bold text-primary">Novo vendedor</h2>
                <p className="text-xs text-muted-foreground">O acesso é liberado imediatamente.</p>
              </div>
            </div>
          </div>
          <form ref={formRef} onSubmit={onSubmit} className="space-y-4 p-5">
            <div className="space-y-1.5">
              <Label htmlFor="seller-name">Nome completo</Label>
              <Input
                id="seller-name"
                name="name"
                required
                minLength={2}
                maxLength={100}
                autoComplete="name"
                placeholder="Nome do vendedor"
              />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="seller-email">E-mail de acesso</Label>
              <div className="relative">
                <Mail className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
                <Input
                  id="seller-email"
                  name="email"
                  type="email"
                  required
                  maxLength={254}
                  autoComplete="off"
                  placeholder="vendedor@claumaq.com.br"
                  className="pl-9"
                />
              </div>
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="seller-password">Senha temporária</Label>
              <div className="relative">
                <KeyRound className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
                <Input
                  id="seller-password"
                  name="password"
                  type={showPassword ? "text" : "password"}
                  required
                  minLength={8}
                  maxLength={72}
                  autoComplete="new-password"
                  placeholder="Mínimo de 8 caracteres"
                  className="px-9"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword((value) => !value)}
                  aria-label={showPassword ? "Ocultar senha" : "Mostrar senha"}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-muted-foreground"
                >
                  {showPassword ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
                </button>
              </div>
              <p className="text-xs text-muted-foreground">
                Anote a senha e entregue ao vendedor. Ela não poderá ser visualizada depois.
              </p>
            </div>
            {formError && (
              <p
                role="alert"
                className="rounded-md bg-destructive/10 p-3 text-sm font-bold text-destructive"
              >
                {formError}
              </p>
            )}
            <Button type="submit" disabled={saving} className="h-11 w-full font-bold">
              <UserPlus /> {saving ? "Cadastrando..." : "Cadastrar vendedor"}
            </Button>
            <div className="rounded-md bg-muted p-3 text-xs leading-relaxed text-muted-foreground">
              O vendedor poderá gerenciar solicitações, propostas, pedidos e equipamentos. Somente
              gestores podem cadastrar novos acessos.
            </div>
          </form>
        </section>

        <section className="min-w-0 overflow-hidden rounded-lg border border-border bg-card">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-5">
            <div>
              <h2 className="font-serif text-xl font-bold text-primary">
                Equipe com acesso ao painel
              </h2>
              <p className="text-sm text-muted-foreground">
                {sellers} vendedor(es) • {team.length - sellers} gestor(es)
              </p>
            </div>
            <span className="flex size-10 items-center justify-center rounded-md bg-primary-container text-primary">
              <Users className="size-5" />
            </span>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
                <tr>
                  <th className="px-5 py-3">Integrante</th>
                  <th className="px-5 py-3">E-mail</th>
                  <th className="px-5 py-3">Perfil</th>
                  <th className="px-5 py-3">Cadastro</th>
                </tr>
              </thead>
              <tbody>
                {teamLoading && (
                  <tr>
                    <td colSpan={4} className="px-5 py-10 text-center text-muted-foreground">
                      Carregando equipe...
                    </td>
                  </tr>
                )}
                {teamError && (
                  <tr>
                    <td colSpan={4} className="px-5 py-10 text-center text-destructive">
                      Não foi possível carregar a equipe. Tente novamente.
                    </td>
                  </tr>
                )}
                {!teamLoading && !teamError && team.length === 0 && (
                  <tr>
                    <td colSpan={4} className="px-5 py-10 text-center text-muted-foreground">
                      Nenhum acesso cadastrado.
                    </td>
                  </tr>
                )}
                {team.map((member) => (
                  <tr key={member.id} className="border-t border-border">
                    <td className="px-5 py-4">
                      <div className="flex items-center gap-3">
                        <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-primary-container font-bold text-primary">
                          {member.name
                            .split(" ")
                            .map((part) => part[0])
                            .slice(0, 2)
                            .join("")
                            .toUpperCase()}
                        </span>
                        <p className="font-bold">
                          {member.name}
                          {member.id === me?.id ? " (você)" : ""}
                        </p>
                      </div>
                    </td>
                    <td className="px-5 py-4 text-muted-foreground">{member.email}</td>
                    <td className="px-5 py-4">
                      {member.role === "admin" ? (
                        <Badge t="gold">Gestor</Badge>
                      ) : member.role === "seller" ? (
                        <Badge t="navy">Vendedor</Badge>
                      ) : (
                        <Badge t="gray">Sem acesso</Badge>
                      )}
                    </td>
                    <td className="px-5 py-4 text-xs text-muted-foreground">
                      {formatDateTime(member.createdAt)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      </div>
    </>
  );
}
