-- ============================================================================
-- BFME map toolchain — bridge schema (Supabase / Postgres)
-- ============================================================================
-- Транспорт по умолчанию сейчас — GitHub (agent/cmd + agent/results).
-- Эта схема нужна, как только Supabase-коннектор оживёт: он даст нормальный
-- двусторонний канал без кэша CDN и без коммитов на каждый чих.
--
-- УЖЕ ПРИМЕНЕНО к проекту bfme-bridge (ref exkecvzxmlqkerrgngfp, eu-central-1).
-- Этот файл — документация и способ пересоздать схему на чистом проекте:
-- create_migration / execute_query в коннекторе Supabase либо psql -f db/schema.sql.
-- ============================================================================

create extension if not exists "pgcrypto";

-- ПК, на которых крутится агент ------------------------------------------------
create table if not exists agent_hosts (
    id            uuid primary key default gen_random_uuid(),
    hostname      text not null unique,
    os            text,
    agent_version text,
    installed     boolean not null default false,   -- BFME2 найден и тулчейн готов
    bfme_root     text,
    notes         text,
    first_seen    timestamptz not null default now(),
    last_seen     timestamptz not null default now()
);

-- Очередь работ -----------------------------------------------------------------
create table if not exists tasks (
    id           uuid primary key default gen_random_uuid(),
    created_at   timestamptz not null default now(),
    kind         text not null,                    -- probe | inventory | build | run | download
    title        text,
    steps        jsonb not null default '[]'::jsonb,
    target_host  text,                             -- null = любой агент
    status       text not null default 'queued'
                 check (status in ('queued','claimed','running','ok','error','rejected','done','failed','cancelled')),
    claimed_by   text,
    claimed_at   timestamptz,
    attempts     int not null default 0,
    result       jsonb                              -- отчёт агента целиком
);

create index if not exists tasks_queue_idx on tasks (status, created_at);

-- Результаты ---------------------------------------------------------------------
create table if not exists task_results (
    id         bigserial primary key,
    task_id    uuid not null references tasks(id) on delete cascade,
    hostname   text,
    status     text not null,                      -- ok | error | rejected
    steps      jsonb not null default '[]'::jsonb,
    error      text,
    created_at timestamptz not null default now()
);

create index if not exists task_results_task_idx on task_results (task_id);

-- Артефакты сборки карт -----------------------------------------------------------
create table if not exists map_artifacts (
    id         bigserial primary key,
    map_name   text not null,
    version    int  not null default 1,
    git_commit text,
    status     text not null default 'draft'
               check (status in ('draft','built','tested','released','broken')),
    build_log  text,
    size_bytes bigint,
    created_at timestamptz not null default now(),
    unique (map_name, version)
);

-- Атомарный захват задачи агентом --------------------------------------------------
create or replace function claim_task(p_host text)
returns tasks
language sql
as $$
    update tasks
       set status = 'claimed',
           claimed_by = p_host,
           claimed_at = now(),
           attempts = attempts + 1
     where id = (
        select id from tasks
         where status = 'queued'
           and (target_host is null or target_host = p_host)
         order by created_at
         limit 1
         for update skip locked
     )
    returning *;
$$;

-- Захват задачи по хосту -------------------------------------------------------------
grant execute on function claim_task(text) to anon, authenticated, service_role;

-- RLS: всё закрыто, доступ только сервисным ключом агента --------------------------
alter table agent_hosts   enable row level security;
alter table tasks         enable row level security;
alter table task_results  enable row level security;
alter table map_artifacts enable row level security;

-- Осознанно НЕ создаём anon-политик на таблицы: в публичный репозиторий попадут
-- скрипты, но никогда — ключи. Агент ходит с ключом из config.json (папка профиля,
-- ACL только на пользователя). Ключ anon политик не имеет и таблицы не читает,
-- поэтому в config.json нужен именно secret/service-role ключ.
--
-- Задачи можно ставить прямо из песочницы (SQL через коннектор Supabase):
--   insert into tasks (kind, title, steps) values ('probe', 'ping', '[{"action":"lint"}]'::jsonb);
-- Агент забирает queued, ставит claimed, затем пишет status ok|error|rejected и result.
