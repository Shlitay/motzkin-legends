-- "My balance" on /stats (added 2026-12-07, owner's request): how much money
-- a player is up or down this season. Personal only (auth.uid()).
--
-- my_season_balance(p_season_id default current season) -> jsonb
--   paid  = ₪30 for every round the player is approved in this season, a
--           round played on a free round included: the free round is spent
--           prize money, so it is counted on both sides.
--   won   = the prize of every finished round, by stored rank, per
--           jackpot.ts: 1st = the pot minus the 2nd/3rd prizes (cash);
--           2nd = 1 free round (₪30), or 2 (₪60) when the pot is over ₪360
--           (13+ players); 3rd = 1 free round (₪30) only over ₪360. Players
--           tied on a rank split that rank's prize.
--   balance = won - paid.
-- The player count is round_participant_count(), the same one the leaderboard
-- uses for the payout. ₪30 and ₪360 mirror ENTRY_FEE_ILS and
-- BIG_POT_THRESHOLD in jackpot.ts / JackpotBadge.tsx: change them together.
-- Safe to re-run.

begin;

create or replace function my_season_balance(p_season_id uuid default null)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with mine as (
    select r.id as round_id, r.status, rp.rank,
      round_participant_count(r.id) as n,
      (select count(*) from round_participation x
        where x.round_id = r.id and x.rank = rp.rank and x.payment_status = 'approved') as tied
    from round_participation rp
    join rounds r on r.id = rp.round_id
      and r.season_id = coalesce(p_season_id, current_season_id())
    where rp.user_id = auth.uid()
      and rp.payment_status = 'approved'
  ),
  prized as (
    select m.*,
      case when m.status = 'finished' then
        (case
           when m.rank = 1 then
             m.n * 30
             - (case when m.n >= 2 then (case when m.n * 30 > 360 then 60 else 30 end) else 0 end)
             - (case when m.n >= 3 and m.n * 30 > 360 then 30 else 0 end)
           when m.rank = 2 and m.n >= 2 then (case when m.n * 30 > 360 then 60 else 30 end)
           when m.rank = 3 and m.n >= 3 and m.n * 30 > 360 then 30
           else 0
         end)::numeric / greatest(m.tied, 1)
      else 0 end as prize
    from mine m
  )
  select jsonb_build_object(
    'rounds', count(*),
    'paid', 30 * count(*),
    'won', round(coalesce(sum(prize), 0)),
    'won_cash', round(coalesce(sum(prize) filter (where rank = 1), 0)),
    'won_free', round(coalesce(sum(prize) filter (where rank in (2, 3)), 0)),
    'balance', round(coalesce(sum(prize), 0)) - 30 * count(*)
  )
  from prized;
$$;

grant execute on function my_season_balance(uuid) to authenticated;

commit;

-- Check: run as yourself in the app; in the SQL editor auth.uid() is null, so
-- this returns zeros there.
-- select my_season_balance();
