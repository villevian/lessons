-- Run once in the project's SQL editor after holiday_checklist_scoped_access.
-- Only the digest of the browser-generated 192-bit capability is persisted.
begin;
alter policy list_access on public.holiday_items
  using (list_digest = (select nullif(current_setting('eve.active_list', true), '')))
  with check (list_digest = (select nullif(current_setting('eve.active_list', true), '')));
grant insert(list_digest,slot) on public.holiday_items to anon;

create or replace function public.eve_sync(
 p_key text, p_slot integer default null, p_done boolean default null,
 p_label text default null, p_amount text default null
) returns table(item integer,done boolean,title text,qty text)
language plpgsql security invoker set search_path = '' as $$
declare d text;
begin
 if p_key is null or p_key !~ '^[0-9a-f]{48}$' then raise exception 'Invalid key'; end if;
 d := encode(sha256(convert_to(p_key,'UTF8')),'hex');
 perform set_config('eve.active_list',d,true);
 if p_slot is not null then
  if p_slot not between 1 and 95 then raise exception 'Invalid item'; end if;
  insert into public.holiday_items(list_digest,slot) values (d,p_slot) on conflict do nothing;
  update public.holiday_items as h
    set checked=coalesce(p_done,h.checked), label=coalesce(p_label,h.label), amount=coalesce(p_amount,h.amount)
    where h.slot=p_slot;
 end if;
 return query select h.slot::integer,h.checked,h.label,h.amount from public.holiday_items h
   where p_slot is null or h.slot=p_slot order by h.slot;
end $$;
revoke all on function public.eve_sync(text,integer,boolean,text,text) from public,authenticated;
grant execute on function public.eve_sync(text,integer,boolean,text,text) to anon;
notify pgrst, 'reload schema';
commit;
