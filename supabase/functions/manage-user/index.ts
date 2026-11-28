import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const roles = new Set(["admin", "mesario", "organizador", "publicador"]);

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Método não permitido." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization) {
    return jsonResponse({ error: "Autenticação obrigatória." }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return jsonResponse({ error: "A função não está configurada no Supabase." }, 500);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) {
    return jsonResponse({ error: "Sessão inválida ou expirada." }, 401);
  }

  const { data: actor, error: actorError } = await adminClient
    .from("profiles")
    .select("role, is_active")
    .eq("id", authData.user.id)
    .maybeSingle();
  if (actorError) {
    return jsonResponse({ error: "Não foi possível verificar as permissões." }, 500);
  }
  if (actor?.role !== "admin" || !actor.is_active) {
    return jsonResponse({ error: "Somente administradores podem gerenciar usuários." }, 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return jsonResponse({ error: "Corpo da requisição inválido." }, 400);
  }

  if (body.action === "create") {
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const name = typeof body.name === "string" ? body.name.trim() : "";
    const password = typeof body.password === "string" ? body.password : "";
    const role = typeof body.role === "string" ? body.role : "";
    if (!email || !name || !password || !roles.has(role)) {
      return jsonResponse({ error: "Informe nome, e-mail, senha e um perfil válido." }, 400);
    }
    if (
      password.length < 10
      || !/[A-Z]/.test(password)
      || !/[a-z]/.test(password)
      || !/\d/.test(password)
      || !/[^A-Za-z0-9]/.test(password)
    ) {
      return jsonResponse({ error: "A senha deve ter 10 caracteres, maiúscula, minúscula, número e símbolo." }, 400);
    }

    const { data: created, error: createError } = await adminClient.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { name },
    });
    if (createError || !created.user) {
      return jsonResponse({ error: createError?.message || "Não foi possível criar o usuário." }, 400);
    }

    const { error: profileError } = await adminClient
      .from("profiles")
      .upsert({
        id: created.user.id,
        email,
        name,
        role,
        is_active: true,
        must_change_password: true,
      });
    if (profileError) {
      const { error: cleanupError } = await adminClient.auth.admin.deleteUser(created.user.id);
      return jsonResponse({
        error: cleanupError
          ? `O perfil não foi salvo e a conta criada não pôde ser removida: ${cleanupError.message}`
          : "Usuário criado, mas o perfil não pôde ser salvo.",
      }, 500);
    }

    return jsonResponse({
      user: {
        id: created.user.id,
        email,
        name,
        role,
        is_active: true,
        must_change_password: true,
      },
    }, 201);
  }

  if (body.action === "delete") {
    const userId = typeof body.userId === "string" ? body.userId : "";
    if (!userId || userId === authData.user.id) {
      return jsonResponse({ error: "Não é possível remover a própria conta." }, 400);
    }

    const { data: target, error: targetError } = await adminClient
      .from("profiles")
      .select("role, is_active")
      .eq("id", userId)
      .maybeSingle();
    if (targetError || !target || !target.is_active) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404);
    }
    if (target.role === "admin") {
      const { count, error: countError } = await adminClient
        .from("profiles")
        .select("id", { count: "exact", head: true })
        .eq("role", "admin")
        .eq("is_active", true);
      if (countError) {
        return jsonResponse({ error: "Não foi possível verificar administradores ativos." }, 500);
      }
      if ((count || 0) <= 1) {
        return jsonResponse({ error: "O último administrador não pode ser removido." }, 400);
      }
    }

    const { error: deleteError } = await adminClient.auth.admin.deleteUser(userId);
    if (deleteError) {
      return jsonResponse({ error: deleteError.message }, 400);
    }
    return jsonResponse({ success: true });
  }

  return jsonResponse({ error: "Ação não suportada." }, 400);
});

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
