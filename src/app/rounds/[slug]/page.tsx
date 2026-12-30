import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import PublicHeader from "@/components/PublicHeader";
import PublicFooter from "@/components/public/PublicFooter";
import { MatchDays, NoteBox, RoundSummary } from "@/components/public/PublicRoundParts";
import { shortTeamName } from "@/lib/constants";
import { formatIsraelDayLabel } from "@/lib/israelTime";
import { getPublicRound, parseRoundSlug, type PublicRound } from "@/lib/publicRounds";
import { DEFAULT_RULES as R } from "@/lib/scoringDefaults";

export const revalidate = 300;

async function load(slug: string): Promise<PublicRound | null> {
  const parsed = parseRoundSlug(slug);
  return parsed ? getPublicRound(parsed[0], parsed[1]) : null;
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const round = await load((await params).slug);
  if (!round) return { title: "מחזור לא נמצא | Prediction Legends" };
  const teams = round.matches
    .slice(0, 3)
    .map((m) => `${shortTeamName(m.home)}–${shortTeamName(m.away)}`)
    .join(", ");
  return {
    title: `מחזור ${round.round_number}, ${round.season_name}: ניחושים ותוצאות | Prediction Legends`,
    description: `${round.matches.length} משחקים במחזור ${round.round_number}: ${teams} ועוד. מה החבר׳ה ניחשו, התוצאות וההפתעות.`,
  };
}

export default async function RoundPage({ params }: { params: Promise<{ slug: string }> }) {
  const round = await load((await params).slug);
  if (!round) notFound();

  const first = round.matches[0]?.kickoff_at;
  const lead =
    round.status === "open"
      ? `המחזור פתוח לניחושים. ${round.matches.length} משחקים, החל מ${first ? formatIsraelDayLabel(first) : ""}.`
      : round.status === "locked"
        ? "המחזור משוחק עכשיו. התוצאות מתעדכנות אוטומטית, ואחרי שהמשחקים של כל יום ננעלים רואים כאן איך החבר׳ה ניחשו."
        : "המחזור הסתיים. כל התוצאות, איך החבר׳ה ניחשו, ומה הפתיע.";

  return (
    <main className="flex min-h-screen flex-col items-center px-4 pb-12 pt-[60px]">
      <PublicHeader />
      <div className="flex w-full max-w-md flex-col gap-3.5 pt-5">
        <div className="flex flex-col gap-1">
          <Link href="/rounds" className="text-xs font-bold text-pitch-600 underline">
            ← כל המחזורים
          </Link>
          <h1 className="text-[28px] font-black leading-tight">
            מחזור {round.round_number} · {round.season_name}
          </h1>
          <p className="text-sm leading-relaxed text-muted">{lead}</p>
        </div>

        {round.note && <NoteBox note={round.note} />}
        <RoundSummary round={round} />

        <h2 className="pt-1 text-[17px] font-extrabold">המשחקים</h2>
        <MatchDays matches={round.matches} />

        <section className="flex flex-col gap-1.5 rounded-[20px] border border-line bg-white p-4 text-sm leading-relaxed">
          <h2 className="text-[17px] font-extrabold">איך עובד הניקוד</h2>
          <p>
            מנחשים תוצאה מדויקת לכל משחק. בול (תוצאה מדויקת) שווה {R.winHit} נקודות, כיוון נכון עם הפרש נכון{" "}
            {R.winTowards + R.sameDiffBonus}, תיקו בכיוון {R.drawTowards}, וכיוון נכון בלבד {R.winTowards}. כל הפרטים ב
            <Link href="/rules" className="font-bold text-pitch-600 underline">
              עמוד החוקים
            </Link>
            .
          </p>
        </section>

        <Link
          href="/"
          className="bg-gold flex h-[52px] items-center justify-center rounded-full text-base font-black text-gold-ink no-underline"
        >
          מצטרפים למחזור הבא
        </Link>
        <PublicFooter />
      </div>
    </main>
  );
}
