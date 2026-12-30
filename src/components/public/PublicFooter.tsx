import Link from "next/link";

// Links at the bottom of every public page (home, /about, /rules, /rounds,
// /contact, /privacy), so Google and visitors can reach all of them.
export default function PublicFooter() {
  return (
    <footer className="flex flex-col items-center gap-2 pt-3">
      <nav aria-label="קישורים" className="flex flex-wrap justify-center gap-x-[18px] gap-y-1 text-[13px] font-bold">
        <Link href="/about" className="inline-flex min-h-9 items-center text-pitch-600 underline">
          איך זה עובד
        </Link>
        <Link href="/rules" className="inline-flex min-h-9 items-center text-pitch-600 underline">
          החוקים
        </Link>
        <Link href="/rounds" className="inline-flex min-h-9 items-center text-pitch-600 underline">
          כל המחזורים
        </Link>
        <Link href="/contact" className="inline-flex min-h-9 items-center text-pitch-600 underline">
          צור קשר
        </Link>
        <Link href="/privacy" className="inline-flex min-h-9 items-center text-pitch-600 underline">
          מדיניות פרטיות
        </Link>
      </nav>
    </footer>
  );
}
