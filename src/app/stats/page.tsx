"use client";

import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import Avatar from "@/components/Avatar";
import BottomNav from "@/components/BottomNav";
import LoadingScreen from "@/components/LoadingScreen";
import SeasonRoad from "@/components/SeasonRoad";
import TopBar from "@/components/TopBar";
import { createClient } from "@/lib/supabase/client";

// "העונה שלי" — personal season stats + milestone road (add-my-season-stats.sql).
// Only the signed-in player's own numbers, current season only (owner,
// 2026-12-01: no switching back to earlier seasons); finished matches only.

type Counted = { n: number; scored: number };
type RoundStat = { round: number; rank: number | null; points: number; exact: number; towards: number; players: number };
type Stats = {
  season_id: string;
  season_name: string;
  matches: number;
  exact: number;
  towards: number;
  miss: number;
  league_matches: number;
  league_exact: number;
  league_towards: number;
  league_avg_round_points: number | null;
  rounds: RoundStat[];
  teams: { team: string; n: number; scored: number }[];
  fav_score: { hi: number; lo: number; n: number; exact: number } | null;
  main: { n: number; scored: number; exact: number };
  israeli: Counted;
  europe: Counted;
  bias: {
    pred_home: number;
    pred_draw: number;
    pred_away: number;
    real_home: number;
    real_draw: number;
    real_away: number;
  };
};

const pct = (a: number, b: number) => (b > 0 ? Math.round((a / b) * 100) : 0);

function Box({ title, note, children }: { title: string; note?: string; children: React.ReactNode }) {
  return (
    <section className="flex flex-col gap-3 rounded-2xl border border-line bg-white p-3">
      <h2 className="flex items-baseline justify-between text-sm font-black">
        {title}
        {note && <small className="text-[11.5px] font-bold text-muted">{note}</small>}
      </h2>
      {children}
    </section>
  );
}

function Insight({ k, v, d, wide = false }: { k: string; v: string; d?: string; wide?: boolean }) {
  return (
    <div
      className={
        "flex min-w-0 flex-col gap-[3px] rounded-xl border border-line bg-[#fbfaf4] px-2.5 py-[9px] " +
        (wide ? "col-span-2" : "")
      }
    >
      <span className="text-[11px] font-bold text-muted">{k}</span>
      <span className="truncate text-[15px] font-black">{v}</span>
      {d && <span className="text-[11px] leading-snug text-muted">{d}</span>}
    </div>
  );
}

function SplitBar({ parts }: { parts: { v: number; c: string }[] }) {
  const total = parts.reduce((s, p) => s + p.v, 0);
  return (
    <div className="flex h-2.5 overflow-hidden rounded-full bg-miss">
      {total > 0 && parts.map((p, i) => <i key={i} className="block h-full" style={{ width: `${(p.v / total) * 100}%`, background: p.c }} />)}
    </div>
  );
}

function Legend({ items }: { items: { label: string; c: string }[] }) {
  return (
    <div className="flex flex-wrap gap-2.5 text-[11.5px] font-bold text-muted">
      {items.map((it) => (
        <span key={it.label} className="inline-flex items-center gap-1">
          <span className="inline-block h-[9px] w-[9px] rounded-sm" style={{ background: it.c }} />
          {it.label}
        </span>
      ))}
    </div>
  );
}

// Rank per finished round. RTL: round 1 on the right; rank 1 at the top.
function RankChart({ rounds }: { rounds: RoundStat[] }) {
  const pts = rounds.filter((r) => r.rank !== null);
  if (pts.length === 0) return <p className="text-center text-xs text-muted">יופיע אחרי המחזור הראשון שהסתיים</p>;
  const maxRank = Math.max(2, ...pts.map((r) => r.players), ...pts.map((r) => r.rank ?? 1));
  const W = 300;
  const left = 34;
  const right = 280;
  const top = 22;
  const bottom = 92;
  const x = (i: number) => (pts.length === 1 ? (left + right) / 2 : right - (i * (right - left)) / (pts.length - 1));
  const y = (rank: number) => top + ((rank - 1) / (maxRank - 1)) * (bottom - top);
  const best = Math.min(...pts.map((r) => r.rank ?? maxRank));
  const line = pts.map((r, i) => `${x(i)},${y(r.rank!)}`).join(" ");
  const area = `M${x(0)} ${y(pts[0].rank!)} ` + pts.slice(1).map((r, i) => `L${x(i + 1)} ${y(r.rank!)}`).join(" ") + ` L${x(pts.length - 1)} ${bottom} L${x(0)} ${bottom}Z`;
  const short = pts.length > 5;
  return (
    <svg viewBox={`0 0 ${W} 122`} className="block h-auto w-full" role="img" aria-label={pts.map((r) => `מחזור ${r.round}: מקום ${r.rank}`).join(", ")}>
      <g stroke="#e3e3dc" strokeWidth="1">
        <line x1={left - 10} y1={top} x2={W - 6} y2={top} />
        <line x1={left - 10} y1={bottom} x2={W - 6} y2={bottom} />
      </g>
      <g fontFamily="var(--font-oswald), sans-serif" fontSize="11" fill="#55645a" textAnchor="end">
        <text x={14} y={top + 4}>1</text>
        <text x={14} y={bottom + 4}>{maxRank}</text>
      </g>
      <path d={area} fill="#1b6b3c" opacity=".08" />
      {pts.length > 1 && <polyline points={line} fill="none" stroke="#1b6b3c" strokeWidth="3" strokeLinejoin="round" strokeLinecap="round" />}
      {pts.map((r, i) => {
        const isBest = r.rank === best;
        return (
          <g key={r.round}>
            <circle cx={x(i)} cy={y(r.rank!)} r={isBest ? 6.5 : 5} fill={isBest ? "#c9a227" : "#fff"} stroke={isBest ? "#fff" : "#1b6b3c"} strokeWidth={isBest ? 2 : 2.5} />
            <text x={x(i)} y={y(r.rank!) - 10} textAnchor="middle" fontFamily="var(--font-oswald), sans-serif" fontSize="12" fontWeight="700" fill="#17231c">
              {r.rank}
            </text>
            <text x={x(i)} y={114} textAnchor="middle" fontSize={short ? 10 : 11} fill="#55645a">
              {short ? r.round : `מחזור ${r.round}`}
            </text>
          </g>
        );
      })}
    </svg>
  );
}

type Balance = { rounds: number; paid: number; won: number; won_cash: number; won_free: number; balance: number };

const ils = (n: number) => `₪${Math.abs(n).toLocaleString("he-IL")}`;

// Money this season: prizes (1st in cash, 2nd/3rd at the value of their free
// rounds) minus ₪30 for every round played. my_season_balance() in
// add-my-season-balance.sql.
function BalanceBox({ b }: { b: Balance }) {
  const tone = b.balance > 0 ? "text-pitch-600" : b.balance < 0 ? "text-danger" : "text-ink";
  const sign = b.balance > 0 ? "+" : b.balance < 0 ? "−" : "";
  return (
    <Box title="המאזן שלי" note={`${b.rounds} מחזורים העונה`}>
      <div className="flex items-baseline justify-between gap-3">
        <span dir="ltr" className={"font-display text-[40px] font-bold leading-none " + tone}>
          {sign}
          {ils(b.balance)}
        </span>
        <span className={"text-sm font-extrabold " + tone}>
          {b.balance > 0 ? "ברווח" : b.balance < 0 ? "בהפסד" : "מאוזן"}
        </span>
      </div>
      <dl className="flex flex-col gap-1.5 border-t border-line pt-2.5 text-[13px]">
        <div className="flex justify-between">
          <dt className="text-muted">דמי השתתפות</dt>
          <dd dir="ltr" className="font-bold">−{ils(b.paid)}</dd>
        </div>
        <div className="flex justify-between">
          <dt className="text-muted">זכיות במקום ראשון</dt>
          <dd dir="ltr" className="font-bold">+{ils(b.won_cash)}</dd>
        </div>
        <div className="flex justify-between">
          <dt className="text-muted">מקום שני ושלישי (סיבובי חינם)</dt>
          <dd dir="ltr" className="font-bold">+{ils(b.won_free)}</dd>
        </div>
      </dl>
      <p className="text-[11.5px] leading-snug text-muted">
        כל מחזור עולה ₪30, גם כשמשחקים על סיבוב חינם. סיבוב חינם נספר לפי שוויו.
      </p>
    </Box>
  );
}

type SeasonRecord = { value: number | null; holders: { name: string; avatar: string | null; round: number }[] };
type Records = { exact: SeasonRecord; towards: SeasonRecord; points: SeasonRecord };

// Season records, league-wide: the best single round in each category.
// season_records() in add-season-records.sql.
function RecordsBox({ r }: { r: Records }) {
  const rows = [
    { label: "הכי הרבה בולים במחזור", unit: "בולים", rec: r.exact },
    { label: "הכי הרבה בכיוון במחזור", unit: "בכיוון", rec: r.towards },
    { label: "הכי הרבה נקודות במחזור", unit: "נקודות", rec: r.points },
  ].filter((x) => x.rec.value !== null && x.rec.holders.length > 0);
  if (rows.length === 0) return null;
  return (
    <Box title="שיאי העונה" note="כל הליגה">
      <div className="flex flex-col divide-y divide-line">
        {rows.map(({ label, unit, rec }) => {
          const shown = rec.holders.slice(0, 3);
          const more = rec.holders.length - shown.length;
          return (
            <div key={label} className="flex items-center gap-3 py-2.5 first:pt-0 last:pb-0">
              <div className="flex w-14 shrink-0 flex-col items-center">
                <span className="font-display text-[28px] font-bold leading-none text-pitch-600">{rec.value}</span>
                <span className="text-[10.5px] font-bold text-muted">{unit}</span>
              </div>
              <div className="flex min-w-0 flex-1 flex-col gap-1">
                <span className="text-xs font-extrabold text-muted">{label}</span>
                {shown.map((h) => (
                  <span key={h.name + h.round} className="flex items-center gap-1.5 text-sm font-extrabold">
                    <span className="border-gold flex h-6 w-6 shrink-0 items-center justify-center overflow-hidden rounded-full [--gold-fill:#F1F1EC]">
                      <Avatar avatar={h.avatar} size={20} />
                    </span>
                    <span className="truncate">{h.name}</span>
                    <span className="shrink-0 text-[11.5px] font-bold text-muted">מחזור {h.round}</span>
                  </span>
                ))}
                {more > 0 && <span className="text-[11.5px] font-bold text-muted">ועוד {more}</span>}
              </div>
            </div>
          );
        })}
      </div>
    </Box>
  );
}

function longestStreak(rounds: RoundStat[]): { longest: number; current: number } {
  let longest = 0;
  let run = 0;
  for (const r of rounds) {
    run = r.exact > 0 ? run + 1 : 0;
    longest = Math.max(longest, run);
  }
  return { longest, current: run };
}

function biasSentence(b: Stats["bias"]): string {
  const pt = b.pred_home + b.pred_draw + b.pred_away;
  const rt = b.real_home + b.real_draw + b.real_away;
  if (pt === 0 || rt === 0) return "";
  const rows = [
    { label: "ניצחון בית", d: pct(b.pred_home, pt) - pct(b.real_home, rt) },
    { label: "תיקו", d: pct(b.pred_draw, pt) - pct(b.real_draw, rt) },
    { label: "ניצחון חוץ", d: pct(b.pred_away, pt) - pct(b.real_away, rt) },
  ];
  const over = rows.reduce((a, r) => (r.d > a.d ? r : a));
  const under = rows.reduce((a, r) => (r.d < a.d ? r : a));
  if (over.d < 8 && under.d > -8) return "הניחושים שלך מאוזנים, כמעט כמו המציאות";
  return `אתה מנחש ${over.label} יותר ממה שקורה, ומעט מדי ${under.label}`;
}

export default function MySeasonPage() {
  const router = useRouter();
  const [supabase] = useState(() => createClient());
  const [stats, setStats] = useState<Stats | null>(null);
  const [balance, setBalance] = useState<Balance | null>(null);
  const [records, setRecords] = useState<Records | null>(null);
  const [loaded, setLoaded] = useState(false);

  useEffect(() => {
    let active = true;
    (async () => {
      const [{ data }, { data: bal }, { data: rec }] = await Promise.all([
        supabase.rpc("my_season_stats", { p_season_id: null }),
        // Hidden until add-my-season-balance.sql runs (the RPC errors → null).
        supabase.rpc("my_season_balance", { p_season_id: null }),
        // Hidden until add-season-records.sql runs.
        supabase.rpc("season_records", { p_season_id: null }),
      ]);
      if (!active) return;
      setStats((data as Stats) ?? null);
      setBalance((bal as Balance) ?? null);
      setRecords((rec as Records) ?? null);
      setLoaded(true);
    })();
    return () => {
      active = false;
    };
  }, [supabase]);

  const s = stats;
  const played = s ? s.exact + s.towards : 0;
  const myAvg = s && s.rounds.length > 0 ? s.rounds.reduce((a, r) => a + r.points, 0) / s.rounds.length : null;
  const bestRound = s && s.rounds.length > 0 ? s.rounds.reduce((a, r) => (r.points > a.points ? r : a)) : null;
  const streak = s ? longestStreak(s.rounds) : { longest: 0, current: 0 };

  const rated = (min: number) => (s?.teams ?? []).filter((t) => t.n >= min);
  const pool = rated(3).length >= 2 ? rated(3) : rated(2);
  const bestTeam = pool.length ? [...pool].sort((a, b) => b.scored / b.n - a.scored / a.n || b.n - a.n)[0] : null;
  const worstTeam = pool.length >= 2 ? [...pool].sort((a, b) => a.scored / a.n - b.scored / b.n || b.n - a.n)[0] : null;
  const showWorst = worstTeam && bestTeam && worstTeam.team !== bestTeam.team && worstTeam.scored / worstTeam.n < bestTeam.scored / bestTeam.n;

  const ilPct = s ? pct(s.israeli.scored, s.israeli.n) : 0;
  const euPct = s ? pct(s.europe.scored, s.europe.n) : 0;

  return (
    <main className="flex min-h-screen flex-col items-center px-4 pb-[180px] pt-[60px]">
      <TopBar />

      {!loaded ? (
        <LoadingScreen />
      ) : (
        <div className="flex w-full max-w-md flex-col gap-3 pt-4">
          <div className="flex items-center justify-between">
            <h1 className="font-display text-2xl font-semibold">העונה שלי</h1>
            <button
              type="button"
              onClick={() => router.back()}
              className="min-h-10 rounded-full bg-[#ECECE6] px-3.5 text-[13px] font-extrabold"
            >
              חזרה
            </button>
          </div>

          {!s ? (
            <p className="py-10 text-center text-sm text-muted">לא הצלחנו לטעון את הנתונים. נסו שוב.</p>
          ) : (
            <>
              <Box title="הדרך שלי" note={`${s.matches} משחקים שהסתיימו`}>
                <SeasonRoad exact={s.exact} towards={s.towards} />
              </Box>

              {balance && balance.rounds > 0 && <BalanceBox b={balance} />}

              {s.matches === 0 ? (
                <p className="py-6 text-center text-sm text-muted">
                  הנתונים יופיעו אחרי המשחק הראשון שלך שהסתיים העונה.
                </p>
              ) : (
                <>
                  <Box title="אחוזי הצלחה" note="מול ממוצע הליגה">
                    <div className="grid grid-cols-3 gap-[7px]">
                      {[
                        { n: `${pct(played, s.matches)}%`, l: "ניחושים עם נקודות", vs: `${pct(s.league_exact + s.league_towards, s.league_matches)}%`, gold: true },
                        { n: `${pct(s.exact, s.matches)}%`, l: "בולים", vs: `${pct(s.league_exact, s.league_matches)}%` },
                        {
                          n: myAvg === null ? "–" : myAvg.toFixed(1),
                          l: "נק׳ למחזור",
                          vs: s.league_avg_round_points === null ? "–" : String(s.league_avg_round_points),
                        },
                      ].map((t) => (
                        <div
                          key={t.l}
                          className={
                            "flex flex-col items-center gap-0.5 rounded-[14px] px-0.5 py-2.5 " +
                            (t.gold ? "border-gold" : "border border-line bg-white")
                          }
                        >
                          <span className="font-display text-2xl font-bold leading-none tabular-nums">{t.n}</span>
                          <span className="text-center text-[11px] font-bold text-muted">{t.l}</span>
                          <span className="text-[10.5px] font-bold text-muted">
                            ליגה <b className="text-pitch-600">{t.vs}</b>
                          </span>
                        </div>
                      ))}
                    </div>
                    <SplitBar
                      parts={[
                        { v: s.exact, c: "#c9a227" },
                        { v: s.towards, c: "#1b6b3c" },
                        { v: s.miss, c: "#d9dad3" },
                      ]}
                    />
                    <Legend
                      items={[
                        { label: `בול ${s.exact}`, c: "#c9a227" },
                        { label: `בכיוון ${s.towards}`, c: "#1b6b3c" },
                        { label: `פספוס ${s.miss}`, c: "#d9dad3" },
                      ]}
                    />
                  </Box>

                  <Box
                    title="המקום שלי לפי מחזור"
                    note={s.rounds.some((r) => r.rank !== null) ? `הכי טוב: מקום ${Math.min(...s.rounds.filter((r) => r.rank !== null).map((r) => r.rank!))}` : undefined}
                  >
                    <RankChart rounds={s.rounds} />
                  </Box>

                  <Box title="תובנות">
                    <div className="grid grid-cols-2 gap-[7px]">
                      {bestTeam && (
                        <Insight k="🔮 הקבוצה שאתה קורא הכי טוב" v={bestTeam.team} d={`${bestTeam.scored} מתוך ${bestTeam.n} עם נקודות`} />
                      )}
                      {showWorst && worstTeam && (
                        <Insight k="🙈 הקבוצה שמפילה אותך" v={worstTeam.team} d={`${worstTeam.scored} מתוך ${worstTeam.n} עם נקודות`} />
                      )}
                      {s.fav_score && (
                        <Insight
                          k="🎯 התוצאה האהובה"
                          v={`${s.fav_score.hi}:${s.fav_score.lo}`}
                          d={`ניחשת אותה ${s.fav_score.n} פעמים, ${s.fav_score.exact} בולים`}
                        />
                      )}
                      {s.rounds.length > 0 && (
                        <Insight
                          k="🔥 רצף בולים"
                          v={`${streak.longest} ${streak.longest === 1 ? "מחזור" : "מחזורים"}`}
                          d={streak.current > 0 && streak.current === streak.longest ? "ברצף עם בול, והרצף עדיין חי" : "ברצף עם לפחות בול אחד"}
                        />
                      )}
                      {s.main.n > 0 && (
                        <Insight
                          k="⭐ משחק הכוכב"
                          v={`${s.main.scored} / ${s.main.n}`}
                          d={`קיבלת נקודות ב־${s.main.scored} משחקי כוכב, ${s.main.exact} בולים`}
                        />
                      )}
                      {bestRound && (
                        <Insight k="🏆 המחזור הכי טוב" v={`מחזור ${bestRound.round} · ${bestRound.points}`} d={`נקודות, ${bestRound.exact} בולים`} />
                      )}
                      {s.israeli.n > 0 && s.europe.n > 0 && (
                        <Insight
                          wide
                          k="🇮🇱 ליגת העל מול 🌍 שאר העולם"
                          v={`${ilPct}% מול ${euPct}%`}
                          d={
                            ilPct === euPct
                              ? "אותו אחוז הצלחה בשניהם"
                              : ilPct > euPct
                                ? "אתה חזק יותר בליגת העל"
                                : "אתה חזק יותר במשחקים מחוץ לליגת העל"
                          }
                        />
                      )}
                      <div className="col-span-2 flex flex-col gap-1.5 rounded-xl border border-line bg-[#fbfaf4] px-2.5 py-[9px]">
                        <span className="text-[11px] font-bold text-muted">⚖️ איך אתה מנחש מול מה שקרה</span>
                        {[
                          { label: "אתה", v: [s.bias.pred_home, s.bias.pred_draw, s.bias.pred_away] },
                          { label: "במציאות", v: [s.bias.real_home, s.bias.real_draw, s.bias.real_away] },
                        ].map((row) => (
                          <div key={row.label} className="grid grid-cols-[58px_1fr] items-center gap-2 text-[11.5px] font-bold text-muted">
                            <span>{row.label}</span>
                            <SplitBar
                              parts={[
                                { v: row.v[0], c: "#1b6b3c" },
                                { v: row.v[1], c: "#c98a34" },
                                { v: row.v[2], c: "#55645a" },
                              ]}
                            />
                          </div>
                        ))}
                        <Legend
                          items={[
                            { label: "ניצחון בית", c: "#1b6b3c" },
                            { label: "תיקו", c: "#c98a34" },
                            { label: "ניצחון חוץ", c: "#55645a" },
                          ]}
                        />
                        <span className="text-[11px] leading-snug text-muted">{biasSentence(s.bias)}</span>
                      </div>
                    </div>
                  </Box>
                </>
              )}

              {records && <RecordsBox r={records} />}

              <p className="text-center text-[11.5px] text-muted">🔒 הנתונים האישיים שלך גלויים רק לך</p>
            </>
          )}
        </div>
      )}

      <BottomNav />
    </main>
  );
}
