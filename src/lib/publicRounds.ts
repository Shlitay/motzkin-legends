import { createClient } from "@supabase/supabase-js";

// Public round pages (add-public-round-pages.sql): read with the anon key and
// no session, so server components stay cacheable and only ever see what a
// logged-out visitor may see (percentages, results, the winner's nickname).

export type PublicMatch = {
  home: string;
  away: string;
  kickoff_at: string;
  locked: boolean;
  is_final: boolean;
  is_main: boolean;
  home_score: number | null;
  away_score: number | null;
  predictions: number | null;
  pct_home: number | null;
  pct_draw: number | null;
  pct_away: number | null;
  top_score: string | null;
  top_score_pct: number | null;
  exact: number | null;
  pct_direction: number | null;
};

export type PublicRound = {
  season_no: number;
  season_name: string;
  round_number: number;
  status: "open" | "locked" | "finished";
  note: string | null;
  participants: number | null;
  matches: PublicMatch[];
  summary: {
    bullseyes: number;
    surprise: PublicMatch | null;
    winner_nickname: string | null;
    winner_points: number | null;
    winners: number;
  } | null;
};

export type PublicRoundListItem = {
  season_no: number;
  season_name: string;
  round_number: number;
  status: "open" | "locked" | "finished";
  first_kickoff: string;
  last_kickoff: string;
  matches: number;
  has_note: boolean;
};

function anon() {
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

// Newest first. Empty if the migration hasn't run yet (pages then hide
// their round sections instead of failing).
export async function getPublicRounds(): Promise<PublicRoundListItem[]> {
  const { data, error } = await anon().rpc("public_rounds");
  if (error || !Array.isArray(data)) return [];
  return data as PublicRoundListItem[];
}

export async function getPublicRound(seasonNo: number, roundNumber: number): Promise<PublicRound | null> {
  const { data, error } = await anon().rpc("public_round", { p_season_no: seasonNo, p_round_number: roundNumber });
  if (error || !data) return null;
  return data as PublicRound;
}

// /rounds/2-7 = season 2, round 7.
export const roundSlug = (r: { season_no: number; round_number: number }) => `${r.season_no}-${r.round_number}`;

export function parseRoundSlug(slug: string): [number, number] | null {
  const m = /^(\d{1,3})-(\d{1,3})$/.exec(slug);
  return m ? [Number(m[1]), Number(m[2])] : null;
}
