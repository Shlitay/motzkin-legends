-- Free rounds (added 2026-12-01, owner's request). 2nd and 3rd place don't get
-- money: they get free rounds (src/lib/jackpot.ts, /rules). Up to 12 players
-- (pot up to ₪360): 2nd gets 1 free round. 13 or more: 2nd gets 2, 3rd gets 1.
-- A player with free rounds left doesn't see the Paybox popup or box: their
-- first predictions of a round approve them on a free round automatically.
--
-- 1) round_participation.paid_with_free_round: this round was played on a
--    free round. A manager approve/unapprove clears it (the credit comes
--    back); /manager's end-of-round reset leaves it alone.
-- 2) free_rounds_earned(user): free rounds won in finished rounds, counted
--    from FREE_ROUNDS_FROM (season 2 round 3, 28.11.2026 — the first round
--    under this system; earlier free rounds were handled by hand). Rank 2/3 is
--    the stored tiebroken rank; the participant count is the same one the
--    leaderboard uses (round_participant_count). The 12/13 split mirrors
--    BIG_POT_THRESHOLD / ENTRY_FEE_ILS in jackpot.ts (₪360 / ₪30 = 12):
--    change both together.
-- 3) my_free_rounds(): the caller's balance (earned - used).
-- 4) use_free_round(round_id): waiting -> approved on a free round, for the
--    caller only, if they have one left. Never a rejected player or a
--    finished round. Runs the late-approval backfill like
--    confirm_my_payment() (add-self-confirm-payment.sql).
--
-- Safe to re-run.

begin;

alter table round_participation
  add column if not exists paid_with_free_round boolean not null default false;

create or replace function free_rounds_earned(p_user_id uuid)
returns int
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(
    case
      when rp.rank = 2 and n.players >= 13 then 2
      when rp.rank = 2 and n.players >= 2 then 1
      when rp.rank = 3 and n.players >= 13 then 1
      else 0
    end
  ), 0)::int
  from round_participation rp
  join rounds r on r.id = rp.round_id and r.status = 'finished'
  cross join lateral (select round_participant_count(r.id) as players) n
  where rp.user_id = p_user_id
    and rp.rank in (2, 3)
    -- FREE_ROUNDS_FROM: rounds whose first match is on or after 28.11.2026
    and (select min(m.kickoff_at) from matches m where m.round_id = r.id) >= '2026-11-28T00:00:00Z'::timestamptz;
$$;

create or replace function my_free_rounds()
returns int
language sql
stable
security definer
set search_path = public
as $$
  select greatest(
    free_rounds_earned(auth.uid())
    - (select count(*) from round_participation
       where user_id = auth.uid() and paid_with_free_round)::int,
    0
  );
$$;

create or replace function use_free_round(p_round_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_status text;
begin
  if v_uid is null then
    raise exception 'not signed in';
  end if;

  if not exists (select 1 from rounds where id = p_round_id and status <> 'finished') then
    raise exception 'round is not open';
  end if;

  if my_free_rounds() < 1 then
    raise exception 'no free rounds left';
  end if;

  update round_participation
  set payment_status = 'approved', paid_with_free_round = true, self_confirmed_at = null
  where round_id = p_round_id and user_id = v_uid and payment_status = 'waiting';

  select payment_status into v_status
  from round_participation
  where round_id = p_round_id and user_id = v_uid;

  if v_status = 'approved' then
    perform backfill_late_approval(p_round_id, v_uid);
  end if;

  return v_status;
end;
$$;

revoke all on function free_rounds_earned(uuid) from public;
revoke all on function my_free_rounds() from public;
revoke all on function use_free_round(uuid) from public;
grant execute on function my_free_rounds() to authenticated;
grant execute on function use_free_round(uuid) to authenticated;

commit;

-- Check: who has free rounds right now.
select coalesce(u.nickname, u.full_name) as player,
       free_rounds_earned(u.id) as earned,
       (select count(*) from round_participation rp where rp.user_id = u.id and rp.paid_with_free_round) as used
from users u
where free_rounds_earned(u.id) > 0;
