import Link from "next/link";
import { TEAM_LOGOS, shortTeamName } from "@/lib/constants";
import { formatIsraelDayLabel, formatIsraelTime, israelDateKey } from "@/lib/israelTime";
import { roundSlug, type PublicMatch, type PublicRound, type PublicRoundListItem } from "@/lib/publicRounds";

// Server-rendered pieces of the public round pages (/rounds, /rounds/2-7,
// the home page). Plain HTML for Google: no client JS needed.

function Crest({ team }: { team: string }) {
  const src = TEAM_LOGOS[team];
  if (!src) return <span aria-hidden="true" className="h-7 w-7 shrink-0 rounded-full bg-[#ECECE6]" />;
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt="" width={28} height={28} className="h-7 w-7 shrink-0 object-contain" />;
}

// Home score next to the home team: in RTL flex the first item sits on the right.
function Score({ home, away, muted }: { home: number; away: number; muted?: boolean }) {
  return (
    <span className={"inline-flex items-center gap-1 font-display text-xl font-bold " + (muted ? "text-muted" : "text-ink")}>
      <span>{home}</span>
      <span className="text-[#A3A39B]">:</span>
      <span>{away}</span>
    </span>
  );
}

function parseScore(s: string | null) {
  if (!s) return null;
  const [h, a] = s.split("-").map(Number);
  return Number.isFinite(h) && Number.isFinite(a) ? { h, a } : null;
}

export function MatchBlock({ m }: { m: PublicMatch }) {
  const top = parseScore(m.top_score);
  const hasPct = m.locked && m.predictions !== null && m.predictions > 0;
  return (
    <article className="flex flex-col gap-2.5 rounded-[18px] border border-line bg-white p-3.5">
      <div className="flex items-center gap-2">
        <span className="flex min-w-0 flex-1 items-center gap-2">
          <Crest team={m.home} />
          <span className="truncate text-[15px] font-extrabold">{shortTeamName(m.home)}</span>
        </span>
        {m.home_score !== null && m.away_score !== null ? (
          <Score home={m.home_score} away={m.away_score} muted={!m.is_final} />
        ) : (
          <span className="text-sm font-bold text-muted">{formatIsraelTime(m.kickoff_at)}</span>
        )}
        <span className="flex min-w-0 flex-1 flex-row-reverse items-center gap-2">
          <Crest team={m.away} />
          <span className="truncate text-[15px] font-extrabold">{shortTeamName(m.away)}</span>
        </span>
      </div>
      {m.is_main && (
        <span className="self-center rounded-full bg-gold-light px-2.5 py-0.5 text-[11px] font-extrabold text-[#5C4400]">
          המשחק המרכזי של המחזור
        </span>
      )}
      {hasPct ? (
        <div className="flex flex-col gap-1.5">
          <div className="flex h-2.5 overflow-hidden rounded-full bg-[#ECECE6]" aria-hidden="true">
            <span style={{ width: `${m.pct_home}%` }} className="bg-pitch-600" />
            <span style={{ width: `${m.pct_draw}%` }} className="bg-[#C98A34]" />
            <span style={{ width: `${m.pct_away}%` }} className="bg-[#2E6FB0]" />
          </div>
          <p className="text-xs leading-relaxed text-[#2E3A32]">
            {m.predictions} ניחושים: {m.pct_home}% ניצחון ל{shortTeamName(m.home)}, {m.pct_draw}% תיקו, {m.pct_away}% ניצחון ל
            {shortTeamName(m.away)}.
            {top && (
              <>
                {" "}
                התוצאה הכי פופולרית: <b dir="ltr">{top.a}:{top.h}</b> ({m.top_score_pct}%).
              </>
            )}
          </p>
          {m.is_final && m.exact !== null && (
            <p className="text-xs font-bold text-[#14512D]">
              {m.exact === 0 ? "אף אחד לא פגע בתוצאה המדויקת" : m.exact === 1 ? "משתתף אחד פגע בול" : `${m.exact} משתתפים פגעו בול`}
              {m.pct_direction !== null && ` · ${m.pct_direction}% צדקו בכיוון`}
            </p>
          )}
        </div>
      ) : (
        !m.locked && <p className="text-xs text-muted">מה החבר׳ה ניחשו? נחשף כשהמשחקים של היום ננעלים.</p>
      )}
    </article>
  );
}

// Matches grouped by Israel day, like /predictions.
export function MatchDays({ matches }: { matches: PublicMatch[] }) {
  const days: { key: string; label: string; items: PublicMatch[] }[] = [];
  for (const m of matches) {
    const key = israelDateKey(m.kickoff_at);
    let d = days.find((x) => x.key === key);
    if (!d) days.push((d = { key, label: formatIsraelDayLabel(m.kickoff_at), items: [] }));
    d.items.push(m);
  }
  return (
    <div className="flex flex-col gap-4">
      {days.map((d) => (
        <section key={d.key} className="flex flex-col gap-2">
          <h3 className="text-sm font-extrabold text-muted">{d.label}</h3>
          {d.items.map((m) => (
            <MatchBlock key={m.home + m.away + m.kickoff_at} m={m} />
          ))}
        </section>
      ))}
    </div>
  );
}

export function RoundSummary({ round }: { round: PublicRound }) {
  const s = round.summary;
  if (!s) return null;
  const sur = s.surprise;
  return (
    <section className="flex flex-col gap-3 rounded-[20px] border border-line bg-white p-4">
      <h2 className="text-[17px] font-extrabold">סיכום מחזור {round.round_number}</h2>
      <div className="grid grid-cols-3 gap-2 text-center">
        {[
          [round.participants ?? "—", "משתתפים"],
          [s.bullseyes, "בולים"],
          [round.matches.length, "משחקים"],
        ].map(([v, l]) => (
          <div key={String(l)} className="rounded-xl bg-[#F4F4F0] px-1 py-2.5">
            <b className="block font-display text-[22px]">{v}</b>
            <span className="text-xs text-muted">{l}</span>
          </div>
        ))}
      </div>
      {/* Nickname only, never a real name (owner's call): a winner with no
          nickname is shown without a name. */}
      {s.winners === 1 ? (
        <p className="text-sm leading-relaxed">
          🏆{" "}
          {s.winner_nickname ? (
            <>
              <b>אלוף המחזור: {s.winner_nickname}</b>
              {s.winner_points !== null && ` עם ${s.winner_points} נקודות`}.
            </>
          ) : (
            <b>אלוף המחזור סיים עם {s.winner_points} נקודות.</b>
          )}
        </p>
      ) : s.winners > 1 ? (
        <p className="text-sm leading-relaxed">🏆 המחזור נגמר בשוויון במקום הראשון.</p>
      ) : null}
      {sur && sur.home_score !== null && sur.away_score !== null && (
        <p className="text-sm leading-relaxed text-[#2E3A32]">
          <b>ההפתעה של המחזור:</b> {sur.home} – {sur.away}, שנגמר{" "}
          <b dir="ltr">
            {sur.away_score}:{sur.home_score}
          </b>
          .{" "}
          {sur.pct_direction === 0
            ? "אף משתתף לא צדק אפילו בכיוון."
            : `רק ${sur.pct_direction}% מהמשתתפים צדקו בכיוון${
                sur.exact ? ` ו־${sur.exact === 1 ? "משתתף אחד" : `${sur.exact} משתתפים`} פגעו בול` : ""
              }.`}
        </p>
      )}
    </section>
  );
}

export function NoteBox({ note }: { note: string }) {
  return (
    <section className="flex flex-col gap-1.5 rounded-[20px] bg-pitch-800 p-4 text-chalk">
      <span className="text-xs font-bold text-[#B9D3C1]">מנהל הליגה</span>
      <p className="whitespace-pre-line text-[15px] leading-relaxed">{note}</p>
    </section>
  );
}

const statusLabel = { open: "פתוח לניחושים", locked: "משוחק עכשיו", finished: "הסתיים" } as const;

export function RoundListItem({ r }: { r: PublicRoundListItem }) {
  return (
    <Link
      href={`/rounds/${roundSlug(r)}`}
      className="flex items-center justify-between gap-3 rounded-[16px] border border-line bg-white px-4 py-3 text-ink no-underline hover:bg-[#FAFAF7]"
    >
      <span className="flex flex-col gap-0.5">
        <b className="text-[15px]">
          מחזור {r.round_number} · {r.season_name}
        </b>
        <span className="text-xs text-muted">
          {r.matches} משחקים · {formatIsraelDayLabel(r.first_kickoff)}
        </span>
      </span>
      <span
        className={
          "shrink-0 rounded-full px-2.5 py-1 text-[11px] font-extrabold " +
          (r.status === "finished" ? "bg-[#F4F4F0] text-[#3F4440]" : "bg-green-50 text-[#14512D]")
        }
      >
        {statusLabel[r.status]}
      </span>
    </Link>
  );
}
