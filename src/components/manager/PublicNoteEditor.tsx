"use client";

import { useEffect, useState } from "react";
import { getCurrentRound } from "@/lib/currentRound";
import { createClient } from "@/lib/supabase/client";

// The owner's short text for the current round's PUBLIC page (/rounds/2-7)
// and the home page (rounds.public_note, add-public-round-pages.sql). Anyone
// can read it, signed in or not; only the manager writes it.
export default function PublicNoteEditor() {
  const [supabase] = useState(() => createClient());
  const [round, setRound] = useState<{ id: string; n: number } | null>(null);
  const [note, setNote] = useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<{ text: string; error: boolean } | null>(null);

  useEffect(() => {
    (async () => {
      const r = await getCurrentRound(supabase);
      if (r) {
        setRound({ id: r.id, n: r.round_number });
        const { data } = await supabase.from("rounds").select("public_note").eq("id", r.id).maybeSingle();
        setNote((data?.public_note as string | null) ?? "");
      }
      setLoading(false);
    })();
  }, [supabase]);

  async function save() {
    if (!round) return;
    setSaving(true);
    setMessage(null);
    const { error } = await supabase.rpc("set_round_public_note", { p_round_id: round.id, p_note: note });
    setSaving(false);
    setMessage(error ? { text: error.message, error: true } : { text: "נשמר ✓ (יופיע באתר תוך כמה דקות)", error: false });
  }

  if (loading) return null;
  if (!round) return <p className="text-xs text-muted">אין מחזור פעיל.</p>;

  return (
    <div className="flex flex-col gap-2 border-t border-[#ECECE6] pt-3.5">
      <label htmlFor="pnote" className="text-[13px] font-extrabold">
        הטקסט שלך לדף הציבורי של מחזור {round.n}
      </label>
      <span className="text-xs text-muted">
        מופיע למעלה בדף המחזור באתר ובדף הבית, לכל מי שנכנס (גם בלי להתחבר). 2–4 משפטים: המשחק של המחזור, דעה, תחזית. בלי
        כסף, תשלומים או שמות מלאים.
      </span>
      <textarea
        id="pnote"
        value={note}
        maxLength={1200}
        rows={5}
        onChange={(e) => setNote(e.target.value)}
        className="w-full rounded-xl border-[1.5px] border-miss bg-white px-3 py-2.5 text-[15px] leading-relaxed text-ink outline-none focus-visible:border-pitch-600"
      />
      <div className="flex items-center gap-3">
        <button
          type="button"
          disabled={saving}
          onClick={save}
          className="min-h-[46px] flex-1 rounded-xl bg-pitch-800 text-[15px] font-extrabold text-chalk enabled:hover:bg-pitch-900 disabled:bg-[#B9C2BB]"
        >
          {saving ? "שומר..." : "שמירת הטקסט"}
        </button>
      </div>
      {message && (
        <span className={"text-xs font-semibold " + (message.error ? "text-danger" : "text-[#14512D]")}>{message.text}</span>
      )}
    </div>
  );
}
