-- Validações de Campo: administradores (quem pode adicionar atendentes).
-- Supabase → SQL Editor → New query → cole este arquivo → troque o e-mail na última linha → Run.
-- Administradores: quem pode adicionar atendentes pelo botão "Equipe".
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;
drop policy if exists "cada um ve se e admin" on public.admins;
create policy "cada um ve se e admin" on public.admins for select to authenticated using (user_id = auth.uid());
-- Troque o e-mail abaixo pelo seu:
insert into public.admins (user_id) select id from auth.users where email = 'SEU-EMAIL@exemplo.com' on conflict do nothing;
