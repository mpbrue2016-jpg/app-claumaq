import { createFileRoute } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Check, Pencil, Plus, Trash2, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { PageHeader } from "@/components/claumaq/PageHeader";
import { allEquipmentsQuery } from "@/lib/panel";
import {
  addCategory,
  categoriesQuery,
  countInUse,
  deleteCategory,
  renameCategory,
  type EquipmentCategory,
} from "@/lib/categories";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_authenticated/painel/categorias")({
  head: () => ({
    meta: [
      { title: "Categorias de Equipamentos — CLAUMAQ" },
      {
        name: "description",
        content: "Crie, renomeie e exclua as categorias exibidas na loja virtual CLAUMAQ.",
      },
      { property: "og:title", content: "Categorias de Equipamentos — CLAUMAQ" },
      {
        property: "og:description",
        content: "Área restrita para gestão das categorias do catálogo.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: CategoriesPage,
});

function CategoriesPage() {
  const { data: categories = [] } = useQuery(categoriesQuery());
  const { data: equipments = [] } = useQuery(allEquipmentsQuery());
  const qc = useQueryClient();
  const [newName, setNewName] = useState("");
  const [saving, setSaving] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editName, setEditName] = useState("");

  const refresh = () => {
    qc.invalidateQueries({ queryKey: ["categories"] });
    qc.invalidateQueries({ queryKey: ["equipments"] });
  };

  async function onCreate(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setSaving(true);
    const res = await addCategory(newName);
    setSaving(false);
    if (!res.ok) return void toast.error(res.message);
    toast.success(`Categoria "${res.name}" criada`);
    setNewName("");
    refresh();
  }

  async function onRename(c: EquipmentCategory) {
    const res = await renameCategory(c.id, editName, c.name);
    if (!res.ok) return void toast.error(res.message);
    toast.success(
      res.moved > 0
        ? `Categoria renomeada e ${res.moved} equipamento(s) atualizado(s)`
        : "Categoria renomeada",
    );
    setEditingId(null);
    refresh();
  }

  async function onDelete(c: EquipmentCategory) {
    const used = countInUse(c.name, equipments);
    if (used > 0) {
      toast.error(
        `Existem ${used} equipamento(s) em "${c.name}". Mude a categoria deles antes de excluir.`,
      );
      return;
    }
    if (!confirm(`Excluir a categoria "${c.name}"?`)) return;
    const res = await deleteCategory(c.id);
    if (!res.ok) return void toast.error(res.message);
    toast.success("Categoria excluída");
    refresh();
  }

  return (
    <>
      <PageHeader
        title="Categorias de Equipamentos"
        subtitle="As categorias aparecem nos filtros da loja virtual e no cadastro de equipamentos"
      />
      <div className="grid gap-6 p-6 xl:grid-cols-[420px_minmax(0,1fr)]">
        <form
          onSubmit={onCreate}
          className="grid h-fit gap-3 rounded-lg border border-border bg-card p-5"
        >
          <p className="font-serif text-lg font-bold text-primary">Nova categoria</p>
          <Input
            value={newName}
            onChange={(e) => setNewName(e.target.value)}
            placeholder="Ex.: Frios e Conservação"
            aria-label="Nome da nova categoria"
            maxLength={40}
          />
          <Button type="submit" disabled={saving}>
            <Plus /> Criar categoria
          </Button>
          <p className="text-xs text-muted-foreground">
            Pode ser criada por gestor e por vendedor. O nome fica sem espaços sobrando e com no
            máximo 40 caracteres.
          </p>
        </form>

        <div className="overflow-x-auto rounded-lg border border-border bg-card">
          <table className="w-full text-sm">
            <thead className="bg-muted text-left text-xs uppercase tracking-wide text-muted-foreground">
              <tr>
                <th className="px-4 py-3">Categoria</th>
                <th className="px-4 py-3">Equipamentos</th>
                <th className="px-4 py-3" />
              </tr>
            </thead>
            <tbody>
              {categories.map((c) => {
                const used = countInUse(c.name, equipments);
                const editing = editingId === c.id;
                return (
                  <tr key={c.id} className="border-t border-border">
                    <td className="px-4 py-3">
                      {editing ? (
                        <div className="flex items-center gap-2">
                          <Input
                            value={editName}
                            onChange={(e) => setEditName(e.target.value)}
                            maxLength={40}
                            aria-label={`Novo nome de ${c.name}`}
                            className="h-8 max-w-64"
                          />
                          <Button
                            size="icon"
                            variant="ghost"
                            onClick={() => onRename(c)}
                            aria-label="Salvar nome"
                          >
                            <Check />
                          </Button>
                          <Button
                            size="icon"
                            variant="ghost"
                            onClick={() => setEditingId(null)}
                            aria-label="Cancelar"
                          >
                            <X />
                          </Button>
                        </div>
                      ) : (
                        <span className="font-bold">{c.name}</span>
                      )}
                    </td>
                    <td className="px-4 py-3 font-mono text-xs text-muted-foreground">
                      {used > 0 ? `${used} no catálogo` : "sem uso"}
                    </td>
                    <td className="px-4 py-3 text-right">
                      <Button
                        size="icon"
                        variant="ghost"
                        aria-label="Renomear"
                        onClick={() => {
                          setEditingId(c.id);
                          setEditName(c.name);
                        }}
                      >
                        <Pencil />
                      </Button>
                      <Button
                        size="icon"
                        variant="ghost"
                        onClick={() => onDelete(c)}
                        aria-label="Excluir"
                      >
                        <Trash2 />
                      </Button>
                    </td>
                  </tr>
                );
              })}
              {categories.length === 0 && (
                <tr>
                  <td colSpan={3} className="px-4 py-6 text-center text-muted-foreground">
                    Nenhuma categoria cadastrada.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}
