// Função do Supabase: cria o login de um novo atendente.
// Só funciona para quem está na tabela public.admins (veja supabase/004_admins.sql).
// A chave secreta (service role) fica só aqui no servidor, nunca no site.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST." }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

    // Quem está pedindo?
    const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    const { data: who, error: whoErr } = await admin.auth.getUser(token);
    if (whoErr || !who?.user) return json({ error: "Sua sessão expirou. Entre de novo no app." }, 401);

    // É administrador?
    const { data: adm } = await admin.from("admins").select("user_id").eq("user_id", who.user.id).maybeSingle();
    if (!adm) return json({ error: "Só o administrador pode adicionar atendentes." }, 403);

    const body = await req.json().catch(() => ({}));
    const nome = String(body.nome || "").trim();
    const email = String(body.email || "").trim().toLowerCase();
    const senha = String(body.senha || "");
    if (!nome) return json({ error: "Escreva o nome." }, 400);
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json({ error: "E-mail inválido." }, 400);
    if (senha.length < 8) return json({ error: "A senha precisa ter pelo menos 8 caracteres." }, 400);

    const { data, error } = await admin.auth.admin.createUser({
      email,
      password: senha,
      email_confirm: true,
      user_metadata: { nome },
    });
    if (error) {
      const dup = /already|registered|exists/i.test(error.message || "");
      return json({ error: dup ? "Já existe um atendente com esse e-mail." : "Não foi possível criar: " + error.message }, 400);
    }
    // garante o nome no perfil (o gatilho do setup.sql cria o perfil)
    await admin.from("profiles").upsert({ id: data.user.id, nome, email });
    return json({ id: data.user.id, email });
  } catch (e) {
    return json({ error: "Erro no servidor: " + (e instanceof Error ? e.message : String(e)) }, 500);
  }
});
