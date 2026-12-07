-- Validações de Campo: modelos de checklist por produto (ex.: IsoView).
-- Supabase → SQL Editor → New query → cole este arquivo → Run. Pode rodar de novo sem problema.
-- Ao criar uma unidade de teste num "Checklist de versões", o app usa o modelo cujo produto
-- aparece no campo Produto do projeto; sem modelo, usa a lista genérica.
create table if not exists public.checklist_modelos (
  id text primary key,
  nome text not null,
  produto text not null default '',
  itens jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);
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
