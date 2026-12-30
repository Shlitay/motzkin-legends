import type { Metadata } from "next";
import PublicHeader from "@/components/PublicHeader";
import ContactEmailButton from "@/components/public/ContactEmailButton";
import PublicFooter from "@/components/public/PublicFooter";

export const metadata: Metadata = {
  title: "צור קשר | Prediction Legends",
  description: "שאלות, הצעות, תקלות או רוצים לפתוח ליגה משלכם? כתבו לנו.",
};

export default function ContactPage() {
  return (
    <main className="flex min-h-screen flex-col items-center px-4 pb-12 pt-[60px]">
      <PublicHeader />
      <div className="flex w-full max-w-md flex-col gap-3.5 pt-5">
        <div className="flex flex-col gap-1">
          <h1 className="text-[28px] font-black leading-tight">צור קשר</h1>
          <p className="text-sm leading-relaxed text-muted">
            יש לכם שאלה על המשחק, הצעה לשיפור, משהו שלא עובד כמו שצריך, או שאתם רוצים ליגת ניחושים משלכם עם החבר׳ה? נשמח
            לשמוע.
          </p>
        </div>
        <section className="flex flex-col gap-3 rounded-[20px] border border-line bg-white p-4 text-sm leading-relaxed">
          <h2 className="text-[17px] font-extrabold">כתבו לנו</h2>
          <p>אנחנו עונים בדרך כלל תוך יום או יומיים. אם זו תקלה, ספרו מה ניסיתם לעשות ובאיזה מכשיר, וזה יעזור לנו לתקן מהר.</p>
          <ContactEmailButton />
        </section>
        <section className="flex flex-col gap-1.5 rounded-[20px] border border-line bg-white p-4 text-sm leading-relaxed">
          <h2 className="text-[17px] font-extrabold">כבר משחקים איתנו?</h2>
          <p>
            לשאלות על מחזור מסוים, על אישור השתתפות או על התוצאות, הדרך הכי מהירה היא לפנות ישירות למנהל הליגה שלכם.
          </p>
        </section>
        <PublicFooter />
      </div>
    </main>
  );
}
