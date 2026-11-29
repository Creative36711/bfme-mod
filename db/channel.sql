-- ============================================================================
-- Desktop Bridge — канал агента (Supabase / Postgres)
-- ============================================================================
-- УЖЕ ПРИМЕНЕНО к проекту bridge (ref exkecvzxmlqkerrgngfp, eu-central-1),
-- миграция `agent_channel_functions`. Этот файл — документация и способ
-- пересоздать канал на чистом проекте.
--
-- Схема доверия:
--   * в публичном репозитории лежит только publishable/anon ключ
--     (config/supabase.public.json) — он не читает данные;
--   * права даёт токен агента: генерируется на ПК, в базе хранится только
--     sha256 (agent_host_tokens), сам токен лежит в %USERPROFILE%\desktop-bridge\channel.token;
--   * функции SECURITY DEFINER проверяют токен и работают с таблицами сами,
--     таблицы закрыты RLS (никаких anon-политик на запись);
--   * регистрация ПК — agent_enroll: заголовок x-agent-enroll, токен можно
--     пере-регистрировать (это же делает мост, когда сервер его не узнал).
-- ============================================================================

create extension if not exists pgcrypto;

-- Таблицы -------------------------------------------------------------------
create table if not exists agent_secret (
    id int primary key default 1 check (id = 1),
    token_sha256 text not null,
    updated_at timestamptz not null default now()
);
alter table agent_secret enable row level security;

create table if not exists agent_host_tokens (
    host text primary key,
    token_sha256 text not null,
    created_at timestamptz not null default now()
);
alter table agent_host_tokens enable row level security;

alter table tasks add column if not exists result jsonb;   -- отчёт агента целиком

alter table tasks drop constraint if exists tasks_status_check;
alter table tasks add constraint tasks_status_check
    check (status in ('queued','claimed','running','ok','error','rejected','done','failed','cancelled'));

-- Задачи можно читать публичным ключом (ставятся они только с серверной стороны)
grant usage on schema public to anon, authenticated;
grant select on table tasks to anon, authenticated;
drop policy if exists anon_tasks_view on tasks;
create policy anon_tasks_view on tasks for select to anon, authenticated using (true);

-- Проверка токена -----------------------------------------------------------
create or replace function agent_authorize(p_token text)
returns boolean language sql stable security definer set search_path = public, extensions as $$
    select exists (select 1 from agent_host_tokens where token_sha256 = encode(digest(p_token, 'sha256'), 'hex'))
        or exists (select 1 from agent_secret where id = 1 and token_sha256 = encode(digest(p_token, 'sha256'), 'hex'));
$$;

-- Регистрация ПК ------------------------------------------------------------
create or replace function agent_enroll(p_host text, p_token_sha text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare
    hdr text;
begin
    hdr := coalesce(current_setting('request.headers', true)::json->>'x-agent-enroll', '');
    -- принимаем и новый, и прежний заголовок (уже установленные ПК)
    if hdr not in ('desktop-bridge-2026', 'bfme-2026') then
        return false;
    end if;
    -- перезапись разрешена: иначе ПК, однажды записав токен, навсегда застревает
    -- с ним, даже если база его больше не знает (например, после миграции)
    insert into agent_host_tokens (host, token_sha256) values (p_host, p_token_sha)
    on conflict (host) do update set token_sha256 = excluded.token_sha256;
    return true;
end;
$$;

-- Heartbeat -----------------------------------------------------------------
create or replace function agent_hello(p_token text, p_host text, p_os text, p_root text,
                                      p_map_dir text, p_map_size bigint, p_version text, p_mode text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
    if not agent_authorize(p_token) then return false; end if;
    insert into agent_hosts (hostname, os, installed, root_dir, map_dir, map_size, agent_mode, agent_version, last_seen)
    values (p_host, p_os, true, p_root, p_map_dir, p_map_size, p_mode, p_version, now())
    on conflict (hostname) do update set
        os = excluded.os, installed = true, root_dir = excluded.root_dir,
        map_dir = excluded.map_dir, map_size = excluded.map_size,
        agent_mode = excluded.agent_mode, agent_version = excluded.agent_version,
        last_seen = now();
    return true;
end;
$$;

-- Взять задачу --------------------------------------------------------------
create or replace function agent_claim(p_token text, p_host text)
returns setof tasks language plpgsql security definer set search_path = public, extensions as $$
begin
    if not agent_authorize(p_token) then raise exception 'unauthorized' using errcode = 'P0001'; end if;
    return query
    update tasks set status = 'claimed', claimed_by = p_host, claimed_at = now(), attempts = attempts + 1
     where id = (select id from tasks
                  where status = 'queued' and (target_host is null or target_host = p_host)
                  order by created_at limit 1 for update skip locked)
    returning *;
end;
$$;

-- Отдать результат ----------------------------------------------------------
create or replace function agent_report(p_token text, p_task uuid, p_status text, p_result jsonb, p_host text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
    if not agent_authorize(p_token) then return false; end if;
    if p_status not in ('ok','error','rejected') then p_status := 'error'; end if;
    insert into task_results (task_id, hostname, status, steps)
    values (p_task, p_host, p_status, coalesce(p_result->'steps', '[]'::jsonb));
    update tasks set status = p_status, result = p_result where id = p_task;
    return true;
end;
$$;

-- Старый путь (серверный ключ, без токена) ----------------------------------
create or replace function claim_task(p_host text)
returns setof tasks language sql security definer set search_path = public, extensions as $$
    update tasks set status = 'claimed', claimed_by = p_host, claimed_at = now(), attempts = attempts + 1
     where id = (select id from tasks
                  where status = 'queued' and (target_host is null or target_host = p_host)
                  order by created_at limit 1 for update skip locked)
    returning *;
$$;

grant execute on function agent_authorize(text) to anon, authenticated, service_role;
grant execute on function agent_enroll(text, text) to anon, authenticated, service_role;
grant execute on function agent_hello(text, text, text, text, text, bigint, text, text) to anon, authenticated, service_role;
grant execute on function agent_claim(text, text) to anon, authenticated, service_role;
grant execute on function agent_report(text, uuid, text, jsonb, text) to anon, authenticated, service_role;
grant execute on function claim_task(text) to anon, authenticated, service_role;

-- Поставить задачу:
--   insert into tasks (kind, title, steps)
--   values ('probe', 'ping', '[{"action":"lint"}]'::jsonb);
-- Посмотреть результат:
--   select status, result from tasks order by created_at desc limit 1;
