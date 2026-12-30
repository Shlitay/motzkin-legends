import type { Metadata } from "next";
import Link from "next/link";
import PublicHeader from "@/components/PublicHeader";
import PublicFooter from "@/components/public/PublicFooter";
import { RoundListItem } from "@/components/public/PublicRoundParts";
import { getPublicRounds } from "@/lib/publicRounds";

export const revalidate = 300;

export const metadata: Metadata = {
  title: "כל המחזורים | Prediction Legends",
  description: "ארכיון מחזורי הניחושים של העונה: המשחקים, התוצאות, מה החבר׳ה ניחשו והפתעות כל מחזור.",
};

export default async function RoundsPage() {
  const rounds = await getPublicRounds();
  return (
    <main className="flex min-h-screen flex-col items-center px-4 pb-12 pt-[60px]">
      <PublicHeader />
      <div className="flex w-full max-w-md flex-col gap-3.5 pt-5">
        <div className="flex flex-col gap-1">
          <h1 className="text-[28px] font-black leading-tight">כל המחזורים</h1>
          <p className="text-sm leading-relaxed text-muted">
            בכל מחזור מנחשים 11 משחקים מליגת העל, מגביע המדינה ומהליגות הגדולות באירופה. כאן אפשר לראות את המשחקים של כל
            מחזור, איך החבר׳ה ניחשו (אחרי שהמשחקים ננעלים), ומה קרה בסוף.
          </p>
        </div>
        {rounds.length === 0 ? (
          <p className="text-sm text-muted">עוד אין מחזורים להצגה.</p>
        ) : (
          rounds.map((r) => <RoundListItem key={`${r.season_no}-${r.round_number}`} r={r} />)
        )}
        <p className="text-sm">
          רוצים להצטרף?{" "}
          <Link href="/" className="font-bold text-pitch-600 underline">
            נכנסים עם Google
          </Link>{" "}
          ומנחשים את המחזור הבא.
        </p>
        <PublicFooter />
      </div>
    </main>
  );
}
