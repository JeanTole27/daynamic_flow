-- =====================================================================
-- Notificaciones push (FCM) y recordatorios automáticos.
--
--  * device_tokens: un token de FCM por teléfono, con el idioma de la app.
--    La app lo registra al entrar (register_device) y lo borra al salir.
--  * Cada fila nueva en `notifications` y cada mensaje de chat llaman a la
--    Edge Function `send-push` (pg_net, asíncrono: si el push falla, la
--    acción del usuario no se deshace). La URL y el secreto se guardan en
--    Vault; sin ellos no se envía nada y la app sigue igual.
--  * send_due_reminders (pg_cron, cada minuto) crea los avisos de:
--      - turno que empieza en 15 min,
--      - break que termina en 5 min y break terminado,
--      - olvido de marcar salida (si la persona lo activó).
--    reminder_log evita repetirlos.
--
-- Configuración: supabase/README.md, sección "Notificaciones push".
-- =====================================================================

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;

-- ---------------------------------------------------------------------
-- Tokens de los teléfonos
-- ---------------------------------------------------------------------
create table public.device_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  profile_id uuid not null references public.profiles (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  lang text not null default 'es' check (lang in ('es', 'en')),
  updated_at timestamptz not null default now()
);
create index device_tokens_profile_idx on public.device_tokens (profile_id);

-- Sin políticas: solo se toca con las funciones de abajo y desde la Edge
-- Function (service role).
alter table public.device_tokens enable row level security;

-- Registra (o reasigna) el token de este teléfono a quien llama. Si otra
-- persona usó antes el mismo teléfono, el token pasa a la nueva.
create or replace function public.register_device(
  p_token text,
  p_platform text,
  p_lang text
)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  insert into public.device_tokens (token, profile_id, platform, lang)
  values (p_token, auth.uid(), p_platform, coalesce(p_lang, 'es'))
  on conflict (token) do update set
    profile_id = excluded.profile_id,
    platform = excluded.platform,
    lang = excluded.lang,
    updated_at = now();
end;
$$;

create or replace function public.unregister_device(p_token text)
returns void
language sql security definer set search_path = ''
as $$
  delete from public.device_tokens
  where token = p_token and profile_id = auth.uid()
$$;

revoke execute on function public.register_device(text, text, text) from public, anon;
revoke execute on function public.unregister_device(text) from public, anon;
grant execute on function public.register_device(text, text, text) to authenticated;
grant execute on function public.unregister_device(text) to authenticated;

-- ---------------------------------------------------------------------
-- Tipo de aviso (para preferencias y para saber qué abrir al tocarlo)
-- ---------------------------------------------------------------------
alter table public.notifications
  add column kind text not null default 'general'
    check (kind in ('general', 'shift_reminder', 'break', 'forgot_clock_out'));

-- ---------------------------------------------------------------------
-- Envío a la Edge Function
-- ---------------------------------------------------------------------
-- Vault (una vez, en el SQL editor; ver supabase/README.md):
--   select vault.create_secret('https://<ref>.supabase.co/functions/v1/send-push', 'push_function_url');
--   select vault.create_secret('<secreto largo>', 'push_webhook_secret');
create or replace function public.push_dispatch(p_body jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  select decrypted_secret into v_url
  from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret
  from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then
    return;
  end if;
  perform net.http_post(
    url := v_url,
    body := p_body,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret', v_secret
    ),
    timeout_milliseconds := 8000
  );
exception when others then
  -- Un push que no sale nunca debe deshacer lo que hizo el usuario.
  raise warning 'push_dispatch: %', sqlerrm;
end;
$$;

create or replace function public.notifications_push()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform public.push_dispatch(jsonb_build_object('notification_id', new.id));
  return null;
end;
$$;

create trigger notifications_push
  after insert on public.notifications
  for each row execute function public.notifications_push();

create or replace function public.chat_messages_push()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform public.push_dispatch(jsonb_build_object('chat_message_id', new.id));
  return null;
end;
$$;

create trigger chat_messages_push
  after insert on public.chat_messages
  for each row execute function public.chat_messages_push();

revoke execute on function public.push_dispatch(jsonb) from public, anon, authenticated;
revoke execute on function public.notifications_push() from public, anon, authenticated;
revoke execute on function public.chat_messages_push() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Recordatorios automáticos
-- ---------------------------------------------------------------------

-- Qué recordatorio ya salió. ref_at es la hora a la que se refiere (inicio
-- del turno, inicio del break...): si el gerente mueve el turno, el aviso
-- vuelve a salir para la hora nueva.
create table public.reminder_log (
  kind text not null,
  ref_id uuid not null,
  ref_at timestamptz not null,
  created_at timestamptz not null default now(),
  primary key (kind, ref_id, ref_at)
);
alter table public.reminder_log enable row level security;

-- Anticipación del aviso de inicio de turno.
create or replace function public.shift_reminder_lead()
returns interval language sql immutable set search_path = '' as $$ select interval '15 minutes' $$;

create or replace function public.send_due_reminders()
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  r record;
  v_tz text;
  v_len interval := make_interval(secs => public.break_length_s());
begin
  -- 1. Turno que empieza pronto (y la persona aún no ha fichado).
  for r in
    select s.id, s.employee_id, s.starts_at, s.org_id, st.name as site_name
    from public.shifts s
    join public.sites st on st.id = s.site_id
    join public.profiles p on p.id = s.employee_id and p.status = 'active'
    where s.starts_at > now()
      and s.starts_at <= now() + public.shift_reminder_lead()
      and not exists (
        select 1 from public.time_entries te
        where te.employee_id = s.employee_id and te.clock_out_at is null
      )
      and not exists (
        select 1 from public.reminder_log l
        where l.kind = 'shift_start' and l.ref_id = s.id and l.ref_at = s.starts_at
      )
  loop
    insert into public.reminder_log (kind, ref_id, ref_at)
    values ('shift_start', r.id, r.starts_at);
    if coalesce(
      (select shift_reminder from public.notification_prefs where profile_id = r.employee_id),
      true
    ) then
      v_tz := public.org_timezone(r.org_id);
      insert into public.notifications (profile_id, kind, text_es, text_en) values (
        r.employee_id, 'shift_reminder',
        'Tu turno en ' || r.site_name || ' empieza a las '
          || to_char(r.starts_at at time zone v_tz, 'HH24:MI') || '. Recuerda marcar entrada.',
        'Your shift at ' || r.site_name || ' starts at '
          || to_char(r.starts_at at time zone v_tz, 'HH24:MI') || '. Remember to clock in.'
      );
    end if;
  end loop;

  -- 2. Break que termina en 5 minutos.
  for r in
    select te.id, te.employee_id, te.break_started_at
    from public.time_entries te
    where te.clock_out_at is null
      and te.break_started_at is not null
      and now() >= te.break_started_at + v_len - interval '5 minutes'
      and now() < te.break_started_at + v_len
      and not exists (
        select 1 from public.reminder_log l
        where l.kind = 'break_warn' and l.ref_id = te.id and l.ref_at = te.break_started_at
      )
  loop
    insert into public.reminder_log (kind, ref_id, ref_at)
    values ('break_warn', r.id, r.break_started_at);
    insert into public.notifications (profile_id, kind, text_es, text_en) values (
      r.employee_id, 'break',
      'Tu break termina en 5 minutos.',
      'Your break ends in 5 minutes.'
    );
  end loop;

  -- 3. Break terminado y aún sin marcar el regreso.
  for r in
    select te.id, te.employee_id, te.break_started_at
    from public.time_entries te
    where te.clock_out_at is null
      and te.break_started_at is not null
      and now() >= te.break_started_at + v_len
      and not exists (
        select 1 from public.reminder_log l
        where l.kind = 'break_end' and l.ref_id = te.id and l.ref_at = te.break_started_at
      )
  loop
    insert into public.reminder_log (kind, ref_id, ref_at)
    values ('break_end', r.id, r.break_started_at);
    insert into public.notifications (profile_id, kind, text_es, text_en) values (
      r.employee_id, 'break',
      'Tu break terminó. Marca el regreso en la app.',
      'Your break is over. Mark your return in the app.'
    );
  end loop;

  -- 4. Olvido de marcar salida: 15 min después del fin del turno.
  for r in
    select te.id, te.employee_id, s.ends_at
    from public.time_entries te
    join public.shifts s on s.id = te.shift_id
    where te.clock_out_at is null
      and now() >= s.ends_at + interval '15 minutes'
      and not exists (
        select 1 from public.reminder_log l
        where l.kind = 'forgot_out' and l.ref_id = te.id and l.ref_at = s.ends_at
      )
  loop
    insert into public.reminder_log (kind, ref_id, ref_at)
    values ('forgot_out', r.id, r.ends_at);
    if coalesce(
      (select forgot_clock_out from public.notification_prefs where profile_id = r.employee_id),
      false
    ) then
      insert into public.notifications (profile_id, kind, text_es, text_en) values (
        r.employee_id, 'forgot_clock_out',
        'Tu turno terminó y sigues con la entrada abierta. ¿Olvidaste marcar salida?',
        'Your shift is over and you are still clocked in. Did you forget to clock out?'
      );
    end if;
  end loop;

  delete from public.reminder_log where created_at < now() - interval '14 days';
end;
$$;

revoke execute on function public.send_due_reminders() from public, anon, authenticated;

-- Cada minuto. cron.schedule con el mismo nombre reemplaza el anterior.
select cron.schedule('turnos-reminders', '* * * * *', 'select public.send_due_reminders()');
