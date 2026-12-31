# Ligar o site ao Supabase

Sem as variáveis abaixo o site roda em **modo demonstração** (nada é salvo).

1. Em supabase.com, crie um projeto (região South America – São Paulo).
2. **SQL Editor**: cole e rode `01_estrutura.sql` (uma única vez).
3. **SQL Editor**: cole e rode `02_catalogo.sql` (categorias e equipamentos).
4. **Authentication → Sign In / Providers**: desligue **Allow new users to sign up**.
   Obrigatório: com o cadastro aberto, qualquer pessoa vira vendedor e acessa o painel.
5. Na Vercel, em **Settings → Environment Variables**, cadastre:

   | Variável | Onde pegar no Supabase |
   | --- | --- |
   | `VITE_SUPABASE_URL` e `SUPABASE_URL` | Project URL |
   | `VITE_SUPABASE_PUBLISHABLE_KEY` e `SUPABASE_PUBLISHABLE_KEY` | chave *publishable* |
   | `SUPABASE_SERVICE_ROLE_KEY` | chave *secret* (nunca compartilhe nem use prefixo `VITE_`) |

6. Faça **Redeploy** na Vercel.
7. Logo em seguida, abra `/primeiro-acesso` e crie o gerente. Essa tela só funciona enquanto não existe nenhum usuário.

Depois de mudar o catálogo no código, gere o SQL de novo: `bun scripts/gerar-sql-supabase.ts`.
