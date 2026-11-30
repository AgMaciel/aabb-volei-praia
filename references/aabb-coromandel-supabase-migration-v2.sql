-- ============================================================
-- AABB COROMANDEL — MIGRAÇÃO V2
-- Inscrições por capitão, modalidades, regras, financeiro,
-- confirmação por e-mail e estatísticas individuais de atletas.
--
-- Pré-requisito: modelo-base v1 já aplicado no Supabase.
-- Esta migração é aditiva: não apaga nem substitui dados existentes.
-- ============================================================

begin;

-- 1) MODALIDADES E FORMATOS
create table if not exists public.modalidades (
    id text primary key,
    nome text not null unique,
    descricao text,
    ativa boolean not null default true
);

insert into public.modalidades (id, nome, descricao) values
 ('volei_praia_2x2', 'Vôlei de praia 2x2', 'Duas pessoas por equipe em quadra'),
 ('volei_praia_3x3', 'Vôlei de praia 3x3', 'Três pessoas por equipe em quadra'),
 ('volei_praia_4x4', 'Vôlei de praia 4x4', 'Quatro pessoas por equipe em quadra'),
 ('beach_tennis', 'Beach tennis', 'Competição de beach tennis'),
 ('beach_soccer', 'Beach soccer', 'Futebol de areia')
on conflict (id) do nothing;

alter table public.torneios
    add column if not exists modalidade_id text references public.modalidades(id),
    add column if not exists formato_competicao text not null default 'grupos_e_mata_mata',
    add column if not exists configuracao_regras jsonb not null default '{}'::jsonb,
    add column if not exists minimo_atletas_equipe smallint,
    add column if not exists maximo_atletas_equipe smallint,
    add column if not exists atletas_em_quadra smallint,
    add column if not exists maximo_equipes integer,
    add column if not exists inscricoes_abrem_em timestamptz,
    add column if not exists inscricoes_encerram_em timestamptz,
    add column if not exists limite_inscricoes integer,
    add column if not exists exige_aprovacao_inscricao boolean not null default true,
    add column if not exists exige_pagamento boolean not null default false,
    add column if not exists valor_inscricao numeric(12,2) not null default 0,
    add column if not exists moeda char(3) not null default 'BRL',
    add column if not exists instrucoes_pagamento text,
    add column if not exists contato_organizacao text;

alter table public.torneios
    add constraint torneios_valor_inscricao_nao_negativo
    check (valor_inscricao >= 0);

alter table public.torneios
    add constraint torneios_config_financeira_consistente
    check (
      (exige_pagamento = true and valor_inscricao > 0)
      or (exige_pagamento = false and valor_inscricao = 0)
    );

alter table public.torneios
    add constraint torneios_limites_atletas_validos
    check (
      (minimo_atletas_equipe is null or minimo_atletas_equipe >= 1)
      and (maximo_atletas_equipe is null or maximo_atletas_equipe >= 1)
      and (minimo_atletas_equipe is null or maximo_atletas_equipe is null
           or minimo_atletas_equipe <= maximo_atletas_equipe)
      and (atletas_em_quadra is null or atletas_em_quadra >= 1)
    );

-- Regras específicas por esporte/edição são configuráveis, não codificadas
-- como uma regra universal. Ex.: sets, pontos, vantagem, duração,
-- número de períodos, substituições, dimensões, critérios de desempate.
create table if not exists public.torneio_regras (
    id uuid primary key default gen_random_uuid(),
    torneio_id uuid not null references public.torneios(id) on delete cascade,
    chave text not null,
    valor jsonb not null,
    descricao text,
    atualizado_por uuid references public.perfis(user_id) on delete set null,
    atualizado_em timestamptz not null default now(),
    unique (torneio_id, chave)
);

-- 2) INSCRIÇÕES: capitão cria a inscrição e informa equipe/atletas.
create table if not exists public.inscricoes (
    id uuid primary key default gen_random_uuid(),
    torneio_id uuid not null references public.torneios(id) on delete cascade,
    capitao_user_id uuid not null references auth.users(id) on delete restrict,
    nome_equipe text not null,
    nome_capitao text not null,
    email_contato text not null,
    telefone_contato text,
    observacoes text,
    status text not null default 'rascunho'
      check (status in ('rascunho','enviada','aguardando_pagamento','em_analise',
                        'aprovada','recusada','cancelada','lista_espera')),
    valor_cobrado numeric(12,2) not null default 0 check (valor_cobrado >= 0),
    pagamento_status text not null default 'nao_aplicavel'
      check (pagamento_status in ('nao_aplicavel','pendente','comprovante_enviado',
                                  'pago','isento','estornado','falhou')),
    protocolo text not null unique default
      ('AABB-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
    enviada_em timestamptz,
    analisada_por uuid references public.perfis(user_id) on delete set null,
    analisada_em timestamptz,
    motivo_decisao text,
    criada_em timestamptz not null default now(),
    atualizada_em timestamptz not null default now(),
    unique (torneio_id, id)
);

create index if not exists ix_inscricoes_torneio_status
    on public.inscricoes (torneio_id, status, criada_em desc);
create index if not exists ix_inscricoes_capitao
    on public.inscricoes (capitao_user_id, criada_em desc);

create table if not exists public.inscricao_atletas (
    id uuid primary key default gen_random_uuid(),
    inscricao_id uuid not null references public.inscricoes(id) on delete cascade,
    nome_completo text not null,
    data_nascimento date,
    documento_referencia text,
    email text,
    telefone text,
    numero_camisa text,
    titular boolean not null default true,
    capitao boolean not null default false,
    criado_em timestamptz not null default now()
);

create unique index if not exists ux_inscricao_atleta_nome
    on public.inscricao_atletas (inscricao_id, lower(trim(nome_completo)));

-- Liga a inscrição aprovada à equipe operacional do campeonato.
alter table public.equipes
    add column if not exists inscricao_id uuid unique references public.inscricoes(id) on delete set null,
    add column if not exists capitao_user_id uuid references auth.users(id) on delete set null;

-- 3) FINANCEIRO: valores, cobranças e pagamentos por inscrição.
create table if not exists public.financeiro_inscricoes (
    id uuid primary key default gen_random_uuid(),
    torneio_id uuid not null references public.torneios(id) on delete cascade,
    inscricao_id uuid not null unique references public.inscricoes(id) on delete cascade,
    valor_bruto numeric(12,2) not null check (valor_bruto >= 0),
    desconto numeric(12,2) not null default 0 check (desconto >= 0),
    valor_final numeric(12,2) not null check (valor_final >= 0),
    vencimento_em timestamptz,
    status text not null default 'pendente'
      check (status in ('pendente','pago','isento','cancelado','estornado','atrasado')),
    forma_pagamento text
      check (forma_pagamento is null or forma_pagamento in
        ('pix','dinheiro','cartao_credito','cartao_debito','transferencia','outro')),
    referencia_externa text,
    observacoes text,
    atualizado_por uuid references public.perfis(user_id) on delete set null,
    criado_em timestamptz not null default now(),
    atualizado_em timestamptz not null default now(),
    check (valor_final = greatest(valor_bruto - desconto, 0))
);

create table if not exists public.pagamentos (
    id uuid primary key default gen_random_uuid(),
    financeiro_id uuid not null references public.financeiro_inscricoes(id) on delete cascade,
    valor numeric(12,2) not null check (valor > 0),
    forma_pagamento text not null
      check (forma_pagamento in ('pix','dinheiro','cartao_credito','cartao_debito','transferencia','outro')),
    status text not null default 'pendente'
      check (status in ('pendente','confirmado','recusado','estornado')),
    pago_em timestamptz,
    comprovante_path text,
    transacao_referencia text,
    registrado_por uuid references public.perfis(user_id) on delete set null,
    criado_em timestamptz not null default now()
);

-- 4) E-MAIL: fila/outbox transacional.
-- O trigger grava o evento; uma Supabase Edge Function/serviço confiável
-- consome a fila e envia o e-mail via Resend, SMTP ou provedor equivalente.
create table if not exists public.fila_emails (
    id uuid primary key default gen_random_uuid(),
    torneio_id uuid references public.torneios(id) on delete cascade,
    inscricao_id uuid references public.inscricoes(id) on delete cascade,
    destinatario text not null,
    tipo text not null,
    assunto text not null,
    payload jsonb not null default '{}'::jsonb,
    status text not null default 'pendente'
      check (status in ('pendente','processando','enviado','erro')),
    tentativas smallint not null default 0,
    erro text,
    agendado_em timestamptz not null default now(),
    enviado_em timestamptz,
    criado_em timestamptz not null default now()
);

create index if not exists ix_fila_emails_pendentes
    on public.fila_emails (status, agendado_em)
    where status in ('pendente','erro');

create or replace function public.enfileirar_email_inscricao()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_nome_torneio text;
begin
  if new.status in ('enviada','aguardando_pagamento','em_analise','aprovada')
     and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    select nome into v_nome_torneio
    from public.torneios where id = new.torneio_id;

    insert into public.fila_emails
      (torneio_id, inscricao_id, destinatario, tipo, assunto, payload)
    values
      (new.torneio_id, new.id, new.email_contato,
       case when new.status = 'aprovada' then 'inscricao_aprovada'
            else 'confirmacao_recebimento_inscricao' end,
       case when new.status = 'aprovada'
            then 'Inscrição aprovada — ' || coalesce(v_nome_torneio,'Torneio')
            else 'Confirmação de inscrição — ' || coalesce(v_nome_torneio,'Torneio') end,
       jsonb_build_object(
         'protocolo', new.protocolo,
         'nome_equipe', new.nome_equipe,
         'nome_capitao', new.nome_capitao,
         'torneio', v_nome_torneio,
         'status', new.status,
         'valor_cobrado', new.valor_cobrado,
         'pagamento_status', new.pagamento_status
       ));
  end if;
  return new;
end;
$$;

drop trigger if exists trg_email_inscricao on public.inscricoes;
create trigger trg_email_inscricao
after insert or update of status on public.inscricoes
for each row execute function public.enfileirar_email_inscricao();

-- 5) ESTATÍSTICAS INDIVIDUAIS DE ATLETAS.
-- Catálogo de métricas configurável por modalidade.
create table if not exists public.metricas_estatisticas (
    id uuid primary key default gen_random_uuid(),
    modalidade_id text not null references public.modalidades(id),
    chave text not null,
    nome text not null,
    unidade text not null default 'unidade',
    tipo text not null default 'contador'
      check (tipo in ('contador','decimal','booleano','tempo')),
    descricao text,
    ativa boolean not null default true,
    unique (modalidade_id, chave)
);

-- Eventos individuais durante a partida (ponto, ace, bloqueio,
-- erro, gol, assistência, winner, dupla falta etc.).
create table if not exists public.eventos_atleta (
    id uuid primary key default gen_random_uuid(),
    torneio_id uuid not null,
    partida_id uuid not null,
    equipe_id uuid not null,
    atleta_id uuid not null references public.atletas(id) on delete restrict,
    metrica_id uuid not null references public.metricas_estatisticas(id),
    quantidade numeric(12,3) not null default 1,
    periodo smallint,
    set_numero smallint,
    tempo_jogo_ms bigint,
    observacao text,
    registrado_por uuid references public.perfis(user_id) on delete set null,
    ocorrido_em timestamptz not null default now(),
    criado_em timestamptz not null default now(),
    constraint fk_evento_partida
      foreign key (torneio_id, partida_id)
      references public.partidas(torneio_id, id) on delete cascade,
    constraint fk_evento_equipe
      foreign key (torneio_id, equipe_id)
      references public.equipes(torneio_id, id) on delete cascade,
    check (quantidade >= 0),
    check (tempo_jogo_ms is null or tempo_jogo_ms >= 0)
);

create index if not exists ix_eventos_atleta_torneio
    on public.eventos_atleta (torneio_id, atleta_id, metrica_id);
create index if not exists ix_eventos_partida
    on public.eventos_atleta (partida_id, ocorrido_em);

-- Garante que o atleta registrado pertence à equipe indicada no evento.
create or replace function public.validar_atleta_evento_equipe()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.atletas a
    where a.id = new.atleta_id
      and a.equipe_id = new.equipe_id
      and a.torneio_id = new.torneio_id
  ) then
    raise exception 'O atleta informado não pertence à equipe desta partida/torneio.';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_validar_atleta_evento on public.eventos_atleta;
create trigger trg_validar_atleta_evento
before insert or update on public.eventos_atleta
for each row execute function public.validar_atleta_evento_equipe();

-- View resumida: totais por atleta e métrica.
create or replace view public.v_estatisticas_atletas
with (security_invoker = true) as
select
  ea.torneio_id,
  ea.atleta_id,
  a.nome as atleta_nome,
  ea.equipe_id,
  e.nome as equipe_nome,
  me.modalidade_id,
  me.chave as metrica,
  me.nome as metrica_nome,
  sum(ea.quantidade) as total,
  count(*) as eventos_registrados
from public.eventos_atleta ea
join public.atletas a on a.id = ea.atleta_id
join public.equipes e on e.id = ea.equipe_id
join public.metricas_estatisticas me on me.id = ea.metrica_id
group by ea.torneio_id, ea.atleta_id, a.nome, ea.equipe_id,
         e.nome, me.modalidade_id, me.chave, me.nome;

-- 6) REGRAS PADRÃO DE MÉTRICAS POR MODALIDADE.
-- São catálogos iniciais editáveis; a organização define quais usa.
insert into public.metricas_estatisticas (modalidade_id, chave, nome, unidade)
select m.id, x.chave, x.nome, x.unidade
from (values
 ('volei_praia_2x2','ponto_ataque','Ponto de ataque','ponto'),
 ('volei_praia_2x2','ace','Ace','ponto'),
 ('volei_praia_2x2','bloqueio','Ponto de bloqueio','ponto'),
 ('volei_praia_2x2','erro_nao_forcado','Erro não forçado','erro'),
 ('volei_praia_2x2','defesa','Defesa','ação'),
 ('volei_praia_3x3','ponto_ataque','Ponto de ataque','ponto'),
 ('volei_praia_3x3','ace','Ace','ponto'),
 ('volei_praia_3x3','bloqueio','Ponto de bloqueio','ponto'),
 ('volei_praia_3x3','erro_nao_forcado','Erro não forçado','erro'),
 ('volei_praia_4x4','ponto_ataque','Ponto de ataque','ponto'),
 ('volei_praia_4x4','ace','Ace','ponto'),
 ('volei_praia_4x4','bloqueio','Ponto de bloqueio','ponto'),
 ('volei_praia_4x4','erro_nao_forcado','Erro não forçado','erro'),
 ('beach_tennis','winner','Winner','ponto'),
 ('beach_tennis','ace','Ace','ponto'),
 ('beach_tennis','dupla_falta','Dupla falta','erro'),
 ('beach_tennis','erro_nao_forcado','Erro não forçado','erro'),
 ('beach_soccer','gol','Gol','gol'),
 ('beach_soccer','assistencia','Assistência','assistência'),
 ('beach_soccer','finalizacao','Finalização','chute'),
 ('beach_soccer','defesa_goleiro','Defesa do goleiro','defesa'),
 ('beach_soccer','cartao_amarelo','Cartão amarelo','cartão'),
 ('beach_soccer','cartao_vermelho','Cartão vermelho','cartão')
) as x(modalidade_id, chave, nome, unidade)
join public.modalidades m on m.id = x.modalidade_id
on conflict (modalidade_id, chave) do nothing;

-- 7) RLS
alter table public.torneio_regras enable row level security;
alter table public.inscricoes enable row level security;
alter table public.inscricao_atletas enable row level security;
alter table public.financeiro_inscricoes enable row level security;
alter table public.pagamentos enable row level security;
alter table public.fila_emails enable row level security;
alter table public.metricas_estatisticas enable row level security;
alter table public.eventos_atleta enable row level security;

-- Modalidades e catálogo de métricas: leitura pública.
alter table public.modalidades enable row level security;
drop policy if exists "modalidades_leitura_publica" on public.modalidades;
create policy "modalidades_leitura_publica"
on public.modalidades for select to anon, authenticated using (ativa = true);

drop policy if exists "metricas_leitura_publica" on public.metricas_estatisticas;
create policy "metricas_leitura_publica"
on public.metricas_estatisticas for select to anon, authenticated using (ativa = true);

-- Regras do torneio visíveis publicamente quando o torneio estiver público.
drop policy if exists "regras_leitura_publica_ou_admin" on public.torneio_regras;
create policy "regras_leitura_publica_ou_admin"
on public.torneio_regras for select to anon, authenticated
using (public.torneio_publico(torneio_id) or public.pode_gerenciar_torneio(torneio_id));

drop policy if exists "regras_gerencia" on public.torneio_regras;
create policy "regras_gerencia"
on public.torneio_regras for all to authenticated
using (public.pode_gerenciar_torneio(torneio_id))
with check (public.pode_gerenciar_torneio(torneio_id));

-- Capitão vê/cria/edita sua inscrição enquanto não aprovada;
-- organizador/admin gerencia todas as inscrições do torneio.
drop policy if exists "inscricao_leitura_capitao_organizador" on public.inscricoes;
create policy "inscricao_leitura_capitao_organizador"
on public.inscricoes for select to authenticated
using (
  capitao_user_id = (select auth.uid())
  or public.pode_gerenciar_torneio(torneio_id)
);

drop policy if exists "inscricao_capitao_cria" on public.inscricoes;
create policy "inscricao_capitao_cria"
on public.inscricoes for insert to authenticated
with check (
  capitao_user_id = (select auth.uid())
  and exists (
    select 1 from public.torneios t
    where t.id = torneio_id
      and t.status in ('publicado','em_andamento')
      and (t.inscricoes_abrem_em is null or now() >= t.inscricoes_abrem_em)
      and (t.inscricoes_encerram_em is null or now() <= t.inscricoes_encerram_em)
  )
);

drop policy if exists "inscricao_capitao_edita_rascunho" on public.inscricoes;
create policy "inscricao_capitao_edita_rascunho"
on public.inscricoes for update to authenticated
using (
  capitao_user_id = (select auth.uid())
  and status in ('rascunho','enviada','aguardando_pagamento')
)
with check (
  capitao_user_id = (select auth.uid())
  and status in ('rascunho','enviada','aguardando_pagamento')
);

drop policy if exists "inscricao_organizador_admin_edita" on public.inscricoes;
create policy "inscricao_organizador_admin_edita"
on public.inscricoes for all to authenticated
using (public.pode_gerenciar_torneio(torneio_id))
with check (public.pode_gerenciar_torneio(torneio_id));

drop policy if exists "inscricao_atletas_capitao_organizador" on public.inscricao_atletas;
create policy "inscricao_atletas_capitao_organizador"
on public.inscricao_atletas for all to authenticated
using (
  exists (
    select 1 from public.inscricoes i
    where i.id = inscricao_id
      and (i.capitao_user_id = (select auth.uid())
           or public.pode_gerenciar_torneio(i.torneio_id))
      and (i.capitao_user_id <> (select auth.uid())
           or i.status in ('rascunho','enviada','aguardando_pagamento'))
  )
)
with check (
  exists (
    select 1 from public.inscricoes i
    where i.id = inscricao_id
      and (i.capitao_user_id = (select auth.uid())
           or public.pode_gerenciar_torneio(i.torneio_id))
      and (i.capitao_user_id <> (select auth.uid())
           or i.status in ('rascunho','enviada','aguardando_pagamento'))
  )
);

-- Dados financeiros: somente organizador/admin; capitão recebe
-- status resumido na própria inscrição, nunca acesso à tabela financeira.
drop policy if exists "financeiro_organizador" on public.financeiro_inscricoes;
create policy "financeiro_organizador"
on public.financeiro_inscricoes for all to authenticated
using (public.pode_gerenciar_torneio(torneio_id))
with check (public.pode_gerenciar_torneio(torneio_id));

drop policy if exists "pagamentos_organizador" on public.pagamentos;
create policy "pagamentos_organizador"
on public.pagamentos for all to authenticated
using (
  exists (
    select 1 from public.financeiro_inscricoes f
    where f.id = financeiro_id
      and public.pode_gerenciar_torneio(f.torneio_id)
  )
)
with check (
  exists (
    select 1 from public.financeiro_inscricoes f
    where f.id = financeiro_id
      and public.pode_gerenciar_torneio(f.torneio_id)
  )
);

-- A fila de e-mails não é acessível ao navegador.
drop policy if exists "fila_emails_sem_acesso_direto" on public.fila_emails;
create policy "fila_emails_sem_acesso_direto"
on public.fila_emails for all to authenticated
using (false) with check (false);

-- Estatísticas: leitura pública de eventos de torneio público;
-- gravação por mesário/organizador.
drop policy if exists "eventos_atleta_leitura_publica_ou_autorizada" on public.eventos_atleta;
create policy "eventos_atleta_leitura_publica_ou_autorizada"
on public.eventos_atleta for select to anon, authenticated
using (
  public.torneio_publico(torneio_id)
  or public.pode_operar_partida(torneio_id)
);

drop policy if exists "eventos_atleta_operacao" on public.eventos_atleta;
create policy "eventos_atleta_operacao"
on public.eventos_atleta for all to authenticated
using (public.pode_operar_partida(torneio_id))
with check (public.pode_operar_partida(torneio_id));

-- 8) GRANTS
grant select on public.modalidades, public.metricas_estatisticas to anon, authenticated;
grant select on public.torneio_regras, public.eventos_atleta to anon;
grant select, insert, update, delete on
 public.torneio_regras, public.inscricoes, public.inscricao_atletas,
 public.financeiro_inscricoes, public.pagamentos, public.metricas_estatisticas,
 public.eventos_atleta
to authenticated;

revoke all on public.fila_emails from anon, authenticated;
revoke all on public.financeiro_inscricoes, public.pagamentos from anon;

commit;

-- ============================================================
-- CONFIGURAÇÃO PÓS-MIGRAÇÃO
-- 1. Configure uma Supabase Edge Function para ler fila_emails
--    usando credencial de servidor (service role somente no servidor).
-- 2. Configure o provedor de e-mail (ex.: Resend) como secret da função.
-- 3. Configure SMTP/Auth em Authentication > Email para confirmação
--    de criação da conta. O e-mail da inscrição é um evento separado.
-- 4. Configure modalidade_id e regras em cada torneio.
-- 5. Defina exige_pagamento=false e valor_inscricao=0 para gratuito.
--    Para pago, exige_pagamento=true e valor_inscricao>0.
-- 6. O capitão precisa estar autenticado; a confirmação de inscrição
--    é enviada ao email_contato após envio/status pertinente.
-- ============================================================
