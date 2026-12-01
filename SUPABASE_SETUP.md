# Configuração do Supabase

## 1. Configurar o projeto

1. Aplique `supabase/migrations/20261128160000_initial_schema.sql` pelo SQL Editor ou pela CLI:

   ```powershell
   supabase login
   supabase link --project-ref SEU_PROJECT_REF
   supabase db push
   ```

   O project ref é o identificador na URL do projeto Supabase. Se executar a migration pelo SQL Editor, pule esses três comandos.
2. Em **Authentication → Settings**, desative o cadastro público de usuários. Novas contas devem ser criadas pelo administrador.
3. Em **Authentication → Users**, crie o primeiro usuário administrador com e-mail e senha fortes.
4. Copie o UUID desse usuário e execute no SQL Editor:

   ```sql
   update public.profiles
   set role = 'admin', is_active = true, must_change_password = false
   where id = 'UUID_DO_USUARIO';
   ```

5. Configure as URLs autorizadas em **Authentication → URL Configuration**:
   - Site URL: `https://agmaciel.github.io/aabb-volei-praia/`
   - Redirect URL de desenvolvimento: `http://localhost:5173/**`
6. Publique a função de gestão de contas pela CLI:

   ```powershell
   supabase functions deploy manage-user
   ```

   A função usa `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY` do próprio projeto Supabase. A chave `service_role` nunca deve ser colocada no frontend ou no Git.

## 2. Configurar o frontend

Copie `.env.example` para `.env.local` e preencha com a URL do projeto e a chave pública `anon`/publishable. Esses valores são usados no browser; o controle de acesso é feito por Auth e RLS, não pelo segredo da chave.

Para o deploy via GitHub Actions, cadastre `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` em **Settings → Secrets and variables → Actions**, como **Variables** ou **Secrets** do repositório. O workflow de Pages aceita ambos; `.env.local` existe somente no computador e não é enviado ao GitHub. Como variáveis `VITE_*` são embutidas no JavaScript público, use somente a chave `anon`/publishable, nunca a `service_role` — armazená-la como Secret não a torna privada no site.
Em **Settings → Pages**, selecione **GitHub Actions** como fonte de publicação.

## 3. Funcionamento dos dados

- O estado público do torneio fica em `tournament_state`; visitantes podem ler, mas somente usuários autenticados com perfil autorizado podem gravar.
- As súmulas detalhadas ficam em `admin_state` e não são acessíveis a visitantes anônimos.
- Placar e súmulas sincronizam por Supabase Realtime entre páginas abertas.
- O estado do torneio é armazenado como um documento JSONB único; alterações concorrentes ao mesmo tempo podem prevalecer pela última gravação. Para cada partida, mantenha um único mesário controlando o placar.
- Perfis e permissões ficam em `profiles`; senhas são administradas pelo Supabase Auth.
- Fotos novas são enviadas ao bucket público `tournament-media`, com upload restrito a administradores e publicadores.
- Contas são criadas/removidas pela função `manage-user`, que valida o perfil do administrador antes de usar a chave de serviço.
- Se houver dados antigos no `localStorage` deste navegador, o painel do administrador oferece uma importação explícita. Ela substitui o torneio no Supabase; confirme que esse é o dispositivo com os dados corretos. Contas e senhas locais não são importadas: após a sincronização, os dados antigos de login são removidos do navegador e as contas precisam ser recriadas no Supabase Auth.

Se o projeto usa a CLI do Supabase vinculada ao GitHub, aplique as migrations conforme o workflow adotado; não comite arquivos `.env` ou chaves de serviço.
