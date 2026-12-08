-- Validações de Campo: banco de dados no Supabase.
-- Como usar: Supabase → SQL Editor → New query → cole este arquivo inteiro → Run.
-- Pode rodar de novo sem problema (não apaga dados).

-- Projetos: cada linha é um projeto; os campos ficam em "data" (JSON).
create table if not exists public.projects (
  id text primary key,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);
alter table public.projects enable row level security;

-- Só quem fez login vê e edita. Visitantes sem login não veem nada.
drop policy if exists "equipe le" on public.projects;
drop policy if exists "equipe cria" on public.projects;
drop policy if exists "equipe edita" on public.projects;
drop policy if exists "equipe exclui" on public.projects;
create policy "equipe le" on public.projects for select to authenticated using (true);
create policy "equipe cria" on public.projects for insert to authenticated with check (true);
create policy "equipe edita" on public.projects for update to authenticated using (true) with check (true);
create policy "equipe exclui" on public.projects for delete to authenticated using (true);

-- Salva só os campos alterados, para uma pessoa não apagar o que outra mudou.
create or replace function public.merge_project(p_id text, p_patch jsonb)
returns boolean
language plpgsql
security invoker
set search_path = public
as $$
begin
  update public.projects
     set data = data || p_patch, updated_at = now(), updated_by = auth.uid()
   where id = p_id;
  return found;
end
$$;
revoke execute on function public.merge_project(text, jsonb) from public, anon;
grant execute on function public.merge_project(text, jsonb) to authenticated;

-- Nomes das pessoas (aparecem no histórico).
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null default '',
  email text
);
alter table public.profiles enable row level security;
drop policy if exists "equipe ve perfis" on public.profiles;
drop policy if exists "cada um edita o seu" on public.profiles;
create policy "equipe ve perfis" on public.profiles for select to authenticated using (true);
create policy "cada um edita o seu" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Cria o perfil automaticamente quando um usuário é cadastrado.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, nome, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'nome', split_part(new.email, '@', 1)), new.email)
  on conflict (id) do nothing;
  return new;
end
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Perfis para usuários que já existiam antes deste script.
insert into public.profiles (id, nome, email)
select id, split_part(email, '@', 1), email from auth.users
on conflict (id) do nothing;

-- Atualização em tempo real entre as pessoas.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'projects'
  ) then
    alter publication supabase_realtime add table public.projects;
  end if;
end
$$;

-- Imagens de capa dos projetos (armazenamento privado: só quem fez login vê).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('capas', 'capas', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "equipe ve capas" on storage.objects;
drop policy if exists "equipe envia capas" on storage.objects;
drop policy if exists "equipe troca capas" on storage.objects;
drop policy if exists "equipe apaga capas" on storage.objects;
create policy "equipe ve capas" on storage.objects for select to authenticated using (bucket_id = 'capas');
create policy "equipe envia capas" on storage.objects for insert to authenticated with check (bucket_id = 'capas');
create policy "equipe troca capas" on storage.objects for update to authenticated using (bucket_id = 'capas') with check (bucket_id = 'capas');
create policy "equipe apaga capas" on storage.objects for delete to authenticated using (bucket_id = 'capas');

-- Fotos e arquivos anexados às atividades e aos próximos passos (privado: só quem fez login vê).
insert into storage.buckets (id, name, public, file_size_limit)
values ('anexos', 'anexos', false, 26214400)
on conflict (id) do nothing;

drop policy if exists "equipe ve anexos" on storage.objects;
drop policy if exists "equipe envia anexos" on storage.objects;
drop policy if exists "equipe troca anexos" on storage.objects;
drop policy if exists "equipe apaga anexos" on storage.objects;
create policy "equipe ve anexos" on storage.objects for select to authenticated using (bucket_id = 'anexos');
create policy "equipe envia anexos" on storage.objects for insert to authenticated with check (bucket_id = 'anexos');
create policy "equipe troca anexos" on storage.objects for update to authenticated using (bucket_id = 'anexos') with check (bucket_id = 'anexos');
create policy "equipe apaga anexos" on storage.objects for delete to authenticated using (bucket_id = 'anexos');

-- Administradores: quem pode adicionar atendentes pelo botão "Equipe".
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;
drop policy if exists "cada um ve se e admin" on public.admins;
create policy "cada um ve se e admin" on public.admins for select to authenticated using (user_id = auth.uid());
-- Troque o e-mail abaixo pelo seu e rode:
-- insert into public.admins (user_id) select id from auth.users where email = 'SEU-EMAIL@exemplo.com' on conflict do nothing;

-- Modelos de checklist por produto (ex.: IsoView).
-- Ao criar uma unidade de teste num "Checklist de versões", o app usa o modelo cujo produto
-- aparece no campo Produto do projeto e cuja etapa (bancada/campo) é a da unidade; sem modelo, usa a lista genérica.
create table if not exists public.checklist_modelos (
  id text primary key,
  nome text not null,
  produto text not null default '',
  itens jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);
-- etapa: 'bancada', 'campo' ou vazio (serve para os dois).
alter table public.checklist_modelos add column if not exists etapa text not null default '';
alter table public.checklist_modelos enable row level security;
drop policy if exists "equipe le modelos" on public.checklist_modelos;
drop policy if exists "admins criam modelos" on public.checklist_modelos;
drop policy if exists "admins editam modelos" on public.checklist_modelos;
drop policy if exists "admins excluem modelos" on public.checklist_modelos;
create policy "equipe le modelos" on public.checklist_modelos for select to authenticated using (true);
create policy "admins criam modelos" on public.checklist_modelos for insert to authenticated
  with check (exists (select 1 from public.admins a where a.user_id = auth.uid()));
create policy "admins editam modelos" on public.checklist_modelos for update to authenticated
  using (exists (select 1 from public.admins a where a.user_id = auth.uid()))
  with check (exists (select 1 from public.admins a where a.user_id = auth.uid()));
create policy "admins excluem modelos" on public.checklist_modelos for delete to authenticated
  using (exists (select 1 from public.admins a where a.user_id = auth.uid()));
