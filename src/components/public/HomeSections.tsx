import Link from "next/link";
import GoogleSignInButton from "@/components/GoogleSignInButton";
import { MatchBlock, NoteBox, RoundSummary } from "@/components/public/PublicRoundParts";
import { getPublicRound, getPublicRounds, roundSlug } from "@/lib/publicRounds";
import { DEFAULT_RULES as R } from "@/lib/scoringDefaults";

// The public part of the home page, under the sign-in button (owner-approved
// mockup, 2026-12-30): what the game is, how it works, the points, the
// current round and last round's summary from the app's data, features and
// FAQ. No money here (that's for signed-in players).

function Card({ children, className = "" }: { children: React.ReactNode; className?: string }) {
  return (
    <section className={"flex flex-col gap-2.5 rounded-[20px] border border-line bg-white p-4 " + className}>{children}</section>
  );
}

const steps = [
  { n: 1, cls: "bg-pitch-800 text-chalk", title: "מתחברים עם Google", body: "בוחרים כינוי ואווטאר. בלי סיסמה." },
  {
    n: 2,
    cls: "bg-pitch-600 text-white",
    title: "מנחשים 11 משחקים",
    body: "תוצאה מדויקת לכל משחק. אפשר לשנות עד שהמשחק הראשון של אותו יום מתחיל.",
  },
  {
    n: 3,
    cls: "bg-gold text-gold-ink",
    title: "עוקבים בלייב ומטפסים בטבלה",
    body: "התוצאות והניקוד מתעדכנים אוטומטית. בסוף המחזור מוכרז אלוף.",
  },
];

const points = [
  { name: "בול", ex: "ניחשתם 2:1, נגמר 2:1", pts: R.winHit, gold: true },
  { name: "כיוון + הפרש", ex: "ניחשתם 2:0, נגמר 3:1", pts: R.winTowards + R.sameDiffBonus },
  { name: "כיוון תיקו", ex: "ניחשתם 1:1, נגמר 0:0", pts: R.drawTowards },
  { name: "כיוון", ex: "ניחשתם 1:0, נגמר 3:1", pts: R.winTowards },
];

const features = [
  { title: "תוצאות בזמן אמת", body: "דקת משחק ותוצאה חיה, בלי לרענן", d: "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2" },
  { title: "טיפים לכל משחק", body: "מפגשים קודמים ונתונים לפני שמנחשים", d: "M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10.5c.6.6 1 1.4 1 2.5h6c0-1.1.4-1.9 1-2.5A6 6 0 0 0 12 3z" },
  { title: "טבלת עונה", body: "מי האגדה של כל העונה", d: "M4 20V10M10 20V4M16 20v-7M22 20H2" },
  { title: "העונה שלי", body: "הדרך שלכם, מחזור אחרי מחזור", d: "M3 17l6-6 4 4 8-8M15 7h6v6" },
];

const faq = [
  {
    q: "מאיזה ליגות המשחקים?",
    a: "רוב המשחקים מליגת העל ומגביע המדינה, ולצידם משחקי השבוע הגדולים מאנגליה, ספרד, איטליה, גרמניה וצרפת.",
  },
  { q: "מתי רואים מה החברים ניחשו?", a: "רק אחרי שהמשחק ננעל, כך שאף אחד לא יכול להעתיק." },
  { q: "שכחתי לנחש, מה קורה?", a: "נכנסת ״תוצאת ברירת המחדל״ שבחרתם בפרופיל, כך שלא מפסידים מחזור שלם." },
];

export default async function HomeSections() {
  const rounds = await getPublicRounds();
  const current = rounds[0] ? await getPublicRound(rounds[0].season_no, rounds[0].round_number) : null;
  const prevItem = rounds.find((r) => r.status === "finished" && (!current || r.round_number !== current.round_number));
  const previous =
    current?.status === "finished" ? null : prevItem ? await getPublicRound(prevItem.season_no, prevItem.round_number) : null;

  return (
    <div className="flex flex-col gap-5">
      <Card>
        <h2 className="text-lg font-extrabold">מה זה Prediction Legends?</h2>
        <p className="text-sm leading-relaxed text-[#2E3A32]">
          ליגת ניחושים לכדורגל בין חברים. בכל מחזור מנחשים תוצאה מדויקת ל־11 משחקים מליגת העל ומהליגות הגדולות באירופה,
          צוברים נקודות לפי כמה הניחוש היה קרוב, ומתחרים על המקום הראשון בטבלת המחזור ובטבלת העונה.
        </p>
        <p className="text-sm leading-relaxed text-[#2E3A32]">
          במקום ויכוחים בוואטסאפ על מי ״ידע״ את התוצאה, יש טבלה מסודרת, ניקוד שקוף ותוצאות שמתעדכנות לבד בזמן המשחק.
        </p>
      </Card>

      <section className="flex flex-col gap-3">
        <h2 className="text-lg font-extrabold">איך זה עובד</h2>
        {steps.map((s) => (
          <div key={s.n} className="flex items-start gap-2.5 rounded-2xl border border-line bg-white p-3">
            <span
              className={
                "flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-full font-display font-semibold " + s.cls
              }
            >
              {s.n}
            </span>
            <span className="flex flex-col gap-0.5">
              <b className="text-[15px]">{s.title}</b>
              <span className="text-[13px] leading-normal text-muted">{s.body}</span>
            </span>
          </div>
        ))}
      </section>

      <Card>
        <h2 className="text-lg font-extrabold">כמה נקודות שווה ניחוש</h2>
        {points.map((p) => (
          <div
            key={p.name}
            className={
              "flex items-center justify-between gap-2 rounded-xl px-3 py-2.5 " + (p.gold ? "bg-gold-light" : "bg-[#F4F4F0]")
            }
          >
            <span className="text-sm">
              <b>{p.name}</b> · {p.ex}
            </span>
            <b className={"font-display text-xl " + (p.gold ? "text-[#6E5200]" : "")}>{p.pts}</b>
          </div>
        ))}
        <Link href="/rules" className="text-[13px] font-bold text-pitch-600 underline">
          לכל החוקים ←
        </Link>
      </Card>

      {current && (
        <section className="flex flex-col gap-3">
          <div className="flex items-baseline justify-between gap-2">
            <h2 className="text-lg font-extrabold">
              {current.status === "finished" ? "המחזור האחרון" : "המחזור הנוכחי"} · מחזור {current.round_number}
            </h2>
            <span className="text-xs text-muted">{current.matches.length} משחקים</span>
          </div>
          {current.note && <NoteBox note={current.note} />}
          {current.status === "finished" && <RoundSummary round={current} />}
          {current.matches.slice(0, 3).map((m) => (
            <MatchBlock key={m.home + m.away + m.kickoff_at} m={m} />
          ))}
          <Link href={`/rounds/${roundSlug(current)}`} className="text-[13px] font-bold text-pitch-600 underline">
            לכל {current.matches.length} המשחקים ומה החבר׳ה מנחשים ←
          </Link>
        </section>
      )}

      {previous && (
        <div className="flex flex-col gap-2">
          <RoundSummary round={previous} />
          <Link href={`/rounds/${roundSlug(previous)}`} className="text-[13px] font-bold text-pitch-600 underline">
            לסיכום המלא של מחזור {previous.round_number} ←
          </Link>
        </div>
      )}

      <section className="grid grid-cols-2 gap-2.5">
        {features.map((f) => (
          <div key={f.title} className="flex flex-col gap-1 rounded-2xl border border-line bg-white p-3">
            <svg
              aria-hidden="true"
              width="22"
              height="22"
              viewBox="0 0 24 24"
              fill="none"
              stroke="#1b6b3c"
              strokeWidth="2"
              strokeLinecap="round"
              strokeLinejoin="round"
            >
              <path d={f.d} />
            </svg>
            <b className="text-sm">{f.title}</b>
            <span className="text-xs leading-normal text-muted">{f.body}</span>
          </div>
        ))}
      </section>

      <Card>
        <h2 className="text-lg font-extrabold">שאלות נפוצות</h2>
        {faq.map((f) => (
          <div key={f.q} className="flex flex-col gap-0.5">
            <h3 className="text-sm font-extrabold">{f.q}</h3>
            <p className="text-[13px] leading-relaxed text-[#2E3A32]">{f.a}</p>
          </div>
        ))}
      </Card>

      <GoogleSignInButton
        next="/predictions"
        className="bg-gold flex h-[54px] items-center justify-center rounded-full text-base font-black text-gold-ink"
      >
        מצטרפים למחזור הבא
      </GoogleSignInButton>
    </div>
  );
}
