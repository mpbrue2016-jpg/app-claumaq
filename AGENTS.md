<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `add_connector` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

## CLAUMAQ project rules
- Design follows the uploaded Stitch "CLAUMAQ Design System": navy primary, gold accents, WhatsApp green reserved for quote/contact CTAs; PT Serif headings, PT Sans body, Spline Sans Mono for SKUs/values. Why: user asked to match the Stitch frontend.
- Buyers never sign in: quote requests are anon INSERT-only on quote_requests. Why: "orçamento sem cadastro".
- Staff = any row in user_roles (admin|seller), checked with is_staff(); public signup is disabled and the first account created becomes admin, later ones seller. Why: panel is internal-only.
- Equipment value is always split 50% on confirmation + 50% on delivery (splitInstallments); freight is stored and shown separately, never inside the installments. Why: core commercial rule.
- "Vencida" is derived from status=pendente and valid_until < today, not stored. Why: avoids scheduled jobs.
- Panel reads/writes go straight through the browser Supabase client under RLS. Why: all access rules live in policies.
- Equipment photos upload to the private equipment-photos bucket; image_url stores a 10-year signed URL. Why: public buckets are blocked in this workspace.
- First manager is created at /primeiro-acesso via server fn, only while user_roles is empty; a race loser is deleted. Why: setup without backend access, closed forever after.
- Catalog categories live in the equipment_categories table (public read, staff write), not in a code constant; store filters, the equipment form and the /painel/categorias screen all read it. Why: the team adds categories without a code change.
- Home ad banners live in the banners table (anon reads active only, staff write); images upload to equipment-photos/banners/ with 10-year signed URLs. Why: team edits ads at /painel/anuncios without code.
- Invoice attachments belong to approved proposals and use private invoices storage; opening a message composer never records delivery. Why: attached documents and message drafts do not prove fiscal authorization or recipient delivery.
