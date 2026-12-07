-- =====================================================================
-- Break del empleado y revisión de la entrada anticipada.
--
--  * Break: el empleado elige cuándo tomarlo. Uno por fichaje, de 30 min.
--    start_break / end_break guardan el tiempo; al marcar salida, un break
--    abierto se cierra solo. Si se pasa del tiempo, la app del empleado
--    llama a report_break_overrun y se avisa a los gerentes (una vez).
--  * Entrada anticipada: si alguien ficha más de 5 min antes de su turno,
--    el fichaje queda con early_status = 'pending' y se avisa a los
--    gerentes. review_early_entry decide desde qué hora cuenta:
--      approved → desde que fichó; kept → desde el inicio del turno;
--      adjusted → desde la hora que elija el gerente.
--  * period_hours cuenta desde counted_from (si está decidido), deja fuera
--    el tiempo anticipado aún pendiente y resta el break. Así lo que se
--    paga y factura es solo lo confirmado.
-- =====================================================================

alter table public.time_entries
  add column break_started_at timestamptz,
  add column break_seconds integer not null default 0 check (break_seconds >= 0),
  add column break_taken boolean not null default false,
  add column break_overrun_notified boolean not null default false,
  add column early_status text not null default 'none'
    check (early_status in ('none', 'pending', 'approved', 'kept', 'adjusted')),
  add column counted_from timestamptz,
  add column reviewed_by uuid references public.profiles (id) on delete set null,
  add column reviewed_at timestamptz;

-- Duración del break, en segundos. La app y period_hours usan la misma.
create or replace function public.break_length_s()
returns integer language sql immutable set search_path = '' as $$ select 1800 $$;

-- Minutos de margen antes del turno que no cuentan como entrada anticipada.
create or replace function public.early_margin()
returns interval language sql immutable set search_path = '' as $$ select interval '5 minutes' $$;

-- ---------------------------------------------------------------------
-- Al fichar: detectar entrada anticipada y avisar a los gerentes.
-- ---------------------------------------------------------------------
create or replace function public.time_entries_detect_early()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_shift public.shifts;
  v_name text;
  v_min integer;
begin
  if new.shift_id is null then
    return new;
  end if;
  select * into v_shift from public.shifts where id = new.shift_id;
  if found and new.clock_in_at < v_shift.starts_at - public.early_margin() then
    new.early_status := 'pending';
    select full_name into v_name from public.profiles where id = new.employee_id;
    v_min := ceil(extract(epoch from (v_shift.starts_at - new.clock_in_at)) / 60);
    perform public.notify_managers(
      new.org_id,
      v_name || ' fichó ' || v_min || ' min antes de su turno. Revisa sus horas.',
      v_name || ' clocked in ' || v_min || ' min before their shift. Review their hours.'
    );
  end if;
  return new;
end;
$$;

create trigger time_entries_detect_early
  before insert on public.time_entries
  for each row execute function public.time_entries_detect_early();

-- Al marcar salida, un break abierto se cierra.
create or replace function public.time_entries_close_break()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.clock_out_at is not null and old.clock_out_at is null and new.break_started_at is not null then
    new.break_seconds := new.break_seconds
      + greatest(0, extract(epoch from (new.clock_out_at - new.break_started_at)))::integer;
    new.break_started_at := null;
  end if;
  return new;
end;
$$;

create trigger time_entries_close_break
  before update on public.time_entries
  for each row execute function public.time_entries_close_break();

-- ---------------------------------------------------------------------
-- Break (empleado)
-- ---------------------------------------------------------------------
create or replace function public.start_break()
returns public.time_entries
language plpgsql security definer set search_path = ''
as $$
declare
  v_entry public.time_entries;
begin
  select * into v_entry from public.time_entries
  where employee_id = auth.uid() and clock_out_at is null
  for update;
  if not found then
    raise exception 'not_clocked_in' using errcode = 'P0001';
  end if;
  if v_entry.break_taken then
    raise exception 'break_already_taken' using errcode = 'P0001';
  end if;
  update public.time_entries
  set break_started_at = now(), break_taken = true
  where id = v_entry.id
  returning * into v_entry;
  return v_entry;
end;
$$;

create or replace function public.end_break()
returns public.time_entries
language plpgsql security definer set search_path = ''
as $$
declare
  v_entry public.time_entries;
begin
  select * into v_entry from public.time_entries
  where employee_id = auth.uid() and clock_out_at is null
  for update;
  if not found or v_entry.break_started_at is null then
    raise exception 'not_on_break' using errcode = 'P0001';
  end if;
  update public.time_entries
  set break_seconds = break_seconds
        + greatest(0, extract(epoch from (now() - break_started_at)))::integer,
      break_started_at = null
  where id = v_entry.id
  returning * into v_entry;
  return v_entry;
end;
$$;

-- La app del empleado lo llama cuando el break pasa del tiempo. El servidor
-- comprueba que de verdad se pasó y avisa a los gerentes una sola vez.
create or replace function public.report_break_overrun()
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_entry public.time_entries;
  v_name text;
begin
  select * into v_entry from public.time_entries
  where employee_id = auth.uid() and clock_out_at is null
  for update;
  if not found or v_entry.break_started_at is null or v_entry.break_overrun_notified
     or now() - v_entry.break_started_at < make_interval(secs => public.break_length_s()) then
    return;
  end if;
  update public.time_entries set break_overrun_notified = true where id = v_entry.id;
  select full_name into v_name from public.profiles where id = v_entry.employee_id;
  perform public.notify_managers(
    v_entry.org_id,
    v_name || ' se pasó de su break de 30 min.',
    v_name || ' went over their 30-min break.'
  );
end;
$$;

-- ---------------------------------------------------------------------
-- Revisión de la entrada anticipada (gerente)
-- ---------------------------------------------------------------------
create or replace function public.review_early_entry(
  p_entry_id uuid,
  p_decision text,
  p_counted_from timestamptz default null
)
returns public.time_entries
language plpgsql security definer set search_path = ''
as $$
declare
  v_org uuid := public.current_org_id();
  v_entry public.time_entries;
  v_shift public.shifts;
  v_from timestamptz;
  v_es text;
  v_en text;
  v_tz text;
begin
  if not public.is_manager() then
    raise exception 'not_allowed' using errcode = 'P0001';
  end if;
  select * into v_entry from public.time_entries
  where id = p_entry_id and org_id = v_org
  for update;
  if not found then
    raise exception 'entry_not_found' using errcode = 'P0001';
  end if;
  if v_entry.early_status <> 'pending' then
    raise exception 'already_reviewed' using errcode = 'P0001';
  end if;
  select * into v_shift from public.shifts where id = v_entry.shift_id;

  case p_decision
    when 'approved' then v_from := v_entry.clock_in_at;
    when 'kept' then v_from := v_shift.starts_at;
    when 'adjusted' then
      if p_counted_from is null or p_counted_from < v_entry.clock_in_at
         or p_counted_from > v_shift.starts_at then
        raise exception 'invalid_entry_times' using errcode = 'P0001';
      end if;
      v_from := p_counted_from;
    else
      raise exception 'invalid_decision' using errcode = 'P0001';
  end case;

  update public.time_entries set
    early_status = p_decision,
    counted_from = v_from,
    reviewed_by = auth.uid(),
    reviewed_at = now()
  where id = v_entry.id
  returning * into v_entry;

  v_tz := public.org_timezone(v_org);
  v_es := case p_decision
    when 'approved' then 'Tu gerente aprobó tu entrada de las ' || to_char(v_entry.clock_in_at at time zone v_tz, 'HH24:MI') || '. Cuenta desde esa hora.'
    when 'kept' then 'Tu gerente mantuvo tu horario: cuenta desde las ' || to_char(v_from at time zone v_tz, 'HH24:MI') || '.'
    else 'Tu gerente ajustó tu entrada: cuenta desde las ' || to_char(v_from at time zone v_tz, 'HH24:MI') || '.'
  end;
  v_en := case p_decision
    when 'approved' then 'Your manager approved your ' || to_char(v_entry.clock_in_at at time zone v_tz, 'HH24:MI') || ' clock-in. It counts from then.'
    when 'kept' then 'Your manager kept your schedule: it counts from ' || to_char(v_from at time zone v_tz, 'HH24:MI') || '.'
    else 'Your manager adjusted your clock-in: it counts from ' || to_char(v_from at time zone v_tz, 'HH24:MI') || '.'
  end;
  insert into public.notifications (profile_id, text_es, text_en)
  values (v_entry.employee_id, v_es, v_en);
  return v_entry;
end;
$$;

-- ---------------------------------------------------------------------
-- Horas del periodo: solo lo confirmado, sin el break.
-- ---------------------------------------------------------------------
create or replace function public.period_hours(p_from timestamptz, p_to timestamptz)
returns table (employee_id uuid, hours double precision)
language sql stable security invoker set search_path = ''
as $$
  select te.employee_id,
         sum(greatest(0,
           extract(epoch from (
             least(coalesce(te.clock_out_at, now()), p_to)
             - greatest(
                 case
                   when te.early_status = 'pending' then coalesce(s.starts_at, te.clock_in_at)
                   else coalesce(te.counted_from, te.clock_in_at)
                 end,
                 p_from)))
           - te.break_seconds
           - coalesce(extract(epoch from (now() - te.break_started_at)), 0)
         ) / 3600.0)
  from public.time_entries te
  left join public.shifts s on s.id = te.shift_id
  where te.clock_in_at < p_to
    and coalesce(te.clock_out_at, now()) > p_from
  group by te.employee_id
$$;

revoke execute on function public.start_break() from public, anon;
revoke execute on function public.end_break() from public, anon;
revoke execute on function public.report_break_overrun() from public, anon;
revoke execute on function public.review_early_entry(uuid, text, timestamptz) from public, anon;
grant execute on function public.start_break() to authenticated;
grant execute on function public.end_break() to authenticated;
grant execute on function public.report_break_overrun() to authenticated;
grant execute on function public.review_early_entry(uuid, text, timestamptz) to authenticated;
