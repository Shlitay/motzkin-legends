-- Nickname lock (added 2026-12-19, owner's request): a player who keeps taking
-- someone else's name can't change their nickname until locked_until.
--
-- Enforced by a trigger on users, so it also holds outside the app. Avatar and
-- default score can still be changed. The player sees the Hebrew message below
-- in the profile screen. The SQL editor (no signed-in user) is never blocked.
-- The lock ends by itself. To end it early:
--   delete from nickname_locks where user_id = '...';
-- Re-running restarts the 5 days for the player at the bottom.

begin;

create table if not exists nickname_locks (
  user_id uuid primary key references users(id) on delete cascade,
  locked_until timestamptz not null
);
alter table nickname_locks enable row level security;  -- no policies: players can't read or change it

create or replace function enforce_nickname_lock()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_until timestamptz;
begin
  if new.nickname is distinct from old.nickname and auth.uid() is not null then
    select locked_until into v_until
    from nickname_locks
    where user_id = old.id and locked_until > now();
    if found then
      raise exception 'שינוי הכינוי שלך נחסם על ידי המנהל עד %',
        to_char(v_until at time zone 'Asia/Jerusalem', 'DD.MM.YYYY HH24:MI');
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists lock_nickname_column on users;
create trigger lock_nickname_column
  before update on users
  for each row execute function enforce_nickname_lock();

-- The player: name back to עומר, locked for 5 days.
update users set nickname = 'עומר'
where id = '5bb63dd4-f788-4707-8798-7026ee3abbbe';

insert into nickname_locks (user_id, locked_until)
values ('5bb63dd4-f788-4707-8798-7026ee3abbbe', now() + interval '5 days')
on conflict (user_id) do update set locked_until = excluded.locked_until;

commit;

-- Check: one row, עומר, with the end of the lock (Israel time).
select u.nickname, u.full_name,
       to_char(l.locked_until at time zone 'Asia/Jerusalem', 'DD.MM.YYYY HH24:MI') as locked_until
from nickname_locks l join users u on u.id = l.user_id;
