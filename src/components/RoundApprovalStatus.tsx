"use client";

import { useEffect, useState } from "react";
import { ENTRY_FEE_ILS } from "@/components/JackpotBadge";
import { getCurrentRound, type CurrentRound } from "@/lib/currentRound";
import { createClient } from "@/lib/supabase/client";

export const PAYBOX_GROUP_LINK = "https://links.payboxapp.com/61FepCDmZ7b";

// Fired after a player confirms payment themselves (PaymentPrompt), so the
// chip and the notice reload their status without a page refresh.
export const PARTICIPATION_CHANGED = "participation-changed";

type ParticipationStatus = "waiting" | "approved" | "rejected" | null;

function useParticipation() {
  const [state, setState] = useState<{
    round: CurrentRound;
    status: ParticipationStatus;
    started: boolean;
    // This round is played on a free round (add-free-rounds.sql).
    onFreeRound: boolean;
    // Free rounds still left after this one.
    freeLeft: number;
    // localStorage key for "hide the Paybox box this round" (per player+round).
    hideKey: string;
    hidden: boolean;
  } | null>(null);

  const [version, setVersion] = useState(0);

  useEffect(() => {
    const bump = () => setVersion((v) => v + 1);
    window.addEventListener(PARTICIPATION_CHANGED, bump);
    return () => window.removeEventListener(PARTICIPATION_CHANGED, bump);
  }, []);

  useEffect(() => {
    const supabase = createClient();
    (async () => {
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) return;
      const round = await getCurrentRound(supabase);
      if (!round) return;
      const [{ data }, { data: freeLeft }] = await Promise.all([
        supabase
          .from("round_participation")
          .select("payment_status, paid_with_free_round")
          .eq("user_id", user.id)
          .eq("round_id", round.id)
          .maybeSingle(),
        supabase.rpc("my_free_rounds"),
      ]);
      const hideKey = `paybox-box-hidden:${user.id}:${round.id}`;
      setState({
        round,
        hideKey,
        hidden: localStorage.getItem(hideKey) === "1",
        status: data?.payment_status ?? null,
        onFreeRound: data?.paid_with_free_round ?? false,
        freeLeft: (freeLeft as number | null) ?? 0,
        // First kickoff passed (deadline_at = the round's first kickoff).
        started: Date.now() >= new Date(round.deadline_at).getTime(),
      });
    })();
  }, [version]);

  return state;
}

const checkIcon = (
  <svg aria-hidden="true" width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round">
    <path d="M5 12.5l4.5 4.5L19 7.5" />
  </svg>
);

// Small status chip next to the round title on /predictions.
export function ApprovalChip() {
  const p = useParticipation();
  if (!p || p.round.status !== "open") return null;

  if (p.status === "approved") {
    return (
      <span className="inline-flex items-center gap-[5px] rounded-full bg-green-50 px-2.5 py-1 text-xs font-bold text-[#14512D]">
        {checkIcon}
        ההשתתפות אושרה
      </span>
    );
  }
  if (p.status === "waiting") {
    return (
      <span className="inline-flex items-center gap-[5px] rounded-full bg-cream px-2.5 py-1 text-xs font-bold text-[#6E5200]">
        התשלום לא הושלם
      </span>
    );
  }
  return null;
}

function PayboxLink() {
  return (
    <a
      href={PAYBOX_GROUP_LINK}
      target="_blank"
      rel="noopener noreferrer"
      className="inline-flex min-h-10 items-center justify-center rounded-xl bg-pitch-800 px-4 text-sm font-bold text-chalk hover:bg-pitch-900"
    >
      תשלום ₪{ENTRY_FEE_ILS}‏ בפייבוקס
    </a>
  );
}

// Payment / approval notice for the current round. The Paybox link stays
// until the round's first kickoff — also for approved players (owner's call,
// 2026-11-12) — and after that only for players not approved yet.
export default function RoundApprovalStatus() {
  const p = useParticipation();
  // Hide flow (owner's request, 2026-12-24): after the first predictions the
  // box gets a "hide" button that asks "already paid?". Yes → hidden until
  // the next round (a waiting player is also approved, like "כבר שלחתי").
  // No → the Paybox link is shown and the box stays.
  const [dialog, setDialog] = useState<null | "ask" | "pay">(null);
  const [hiddenNow, setHiddenNow] = useState(false);
  const { confirm, busy, error } = useConfirmPaid(p?.round.id ?? "");
  if (!p || p.round.status !== "open") return null;
  if (p.status === "approved" && p.started) return null;

  if (p.status === "rejected") {
    return (
      <section className="w-full max-w-md rounded-2xl border border-[#F0C9C5] bg-[#FDF1F0] p-4 text-sm font-semibold text-danger">
        הוסרתם ממחזור {p.round.round_number}. פנו למנהל אם זו טעות.
      </section>
    );
  }

  // Free rounds (2nd/3rd place prizes): no Paybox at all.
  if (p.onFreeRound || (p.status !== "approved" && p.freeLeft > 0)) {
    return <FreeRoundBox roundId={p.round.id} status={p.status} onFreeRound={p.onFreeRound} freeLeft={p.freeLeft} />;
  }

  // A player who predicted already has a participation row (waiting/approved).
  const canHide = p.status === "approved" || p.status === "waiting";
  if (canHide && (p.hidden || hiddenNow)) return null;

  async function answerYes() {
    if (p!.status === "waiting" && !(await confirm())) return;
    localStorage.setItem(p!.hideKey, "1");
    setDialog(null);
    setHiddenNow(true);
  }

  return (
    <section className="relative flex w-full max-w-md flex-col gap-3 rounded-2xl border border-[#EAD9A6] bg-cream p-4">
      {canHide && (
        <button
          type="button"
          onClick={() => setDialog("ask")}
          className="absolute left-3 top-3 rounded-full px-2.5 py-1 text-xs font-bold text-[#6E5200] underline underline-offset-2 hover:bg-[#F3E7C2]"
        >
          הסתרה
        </button>
      )}
      {dialog && (
        <div
          className="fixed inset-0 z-50 flex items-end justify-center bg-[rgba(11,42,23,.55)] sm:items-center"
          onClick={() => setDialog(null)}
        >
          <section
            role="dialog"
            aria-modal="true"
            aria-labelledby="hide-paybox-title"
            onClick={(e) => e.stopPropagation()}
            className="flex w-full max-w-md flex-col gap-4 rounded-t-[26px] bg-chalk px-5 pb-5 pt-6 shadow-[0_-10px_30px_rgba(0,0,0,.25)] sm:rounded-[26px]"
          >
            <h2 id="hide-paybox-title" className="text-xl font-black leading-tight">
              {dialog === "ask" ? "כבר שילמתם?" : "אין בעיה, אפשר לשלם עכשיו"}
            </h2>
            {dialog === "ask" ? (
              <div className="flex gap-3">
                <button
                  type="button"
                  onClick={() => void answerYes()}
                  disabled={busy}
                  className="flex h-[52px] flex-1 items-center justify-center rounded-[14px] bg-pitch-800 text-base font-extrabold text-chalk disabled:opacity-60"
                >
                  {busy ? "מאשר..." : "כן, שילמתי"}
                </button>
                <button
                  type="button"
                  onClick={() => setDialog("pay")}
                  className="flex h-[52px] flex-1 items-center justify-center rounded-[14px] border-[1.5px] border-pitch-600 bg-white text-base font-extrabold text-pitch-800"
                >
                  עוד לא
                </button>
              </div>
            ) : (
              <>
                <p className="text-[14px] leading-relaxed text-[#2E3A32]">
                  שלחו ‎{ENTRY_FEE_ILS} ש״ח בקבוצת הפייבוקס. התיבה תישאר למעלה עד שתאשרו שהתשלום נשלח.
                </p>
                <a
                  href={PAYBOX_GROUP_LINK}
                  target="_blank"
                  rel="noopener noreferrer"
                  onClick={() => setDialog(null)}
                  className="bg-gold flex h-[52px] items-center justify-center rounded-[14px] text-base font-black text-gold-ink"
                >
                  שליחת ₪{ENTRY_FEE_ILS}‏ בפייבוקס
                </a>
                <button
                  type="button"
                  onClick={() => setDialog(null)}
                  className="text-sm font-bold text-[#6E5200] underline underline-offset-2"
                >
                  סגירה
                </button>
              </>
            )}
            {error && <span className="text-center text-xs font-semibold text-danger">{error}</span>}
          </section>
        </div>
      )}
      <div className="flex flex-col gap-1 pl-14">
        <span className="text-[15px] font-extrabold text-ink">
          {p.status === "approved"
            ? "ההשתתפות שלכם אושרה ✓"
            : p.status === "waiting"
            ? "עוד שלב אחד: התשלום"
            : `רוצים להשתתף במחזור ${p.round.round_number}?`}
        </span>
        <span className="text-[13px] text-[#6E5200]">
          {p.status === "approved"
            ? "קישור התשלום בפייבוקס נשאר כאן עד שהמחזור מתחיל."
            : p.status === "waiting"
            ? "שלחו בפייבוקס, או אשרו שכבר שלחתם, ותיכנסו מיד."
            : `שולחים ‎${ENTRY_FEE_ILS} ש״ח בפייבוקס ונכנסים לקופה.`}
        </span>
      </div>
      <PayboxLink />
      {p.status === "waiting" && <ConfirmPaidButton roundId={p.round.id} />}
    </section>
  );
}

const freeRoundsText = (n: number) => (n === 1 ? "סיבוב חינם אחד" : `${n} סיבובי חינם`);

function FreeRoundBox({
  roundId,
  status,
  onFreeRound,
  freeLeft,
}: {
  roundId: string;
  status: ParticipationStatus;
  onFreeRound: boolean;
  freeLeft: number;
}) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // Normally the first predictions use the free round on their own
  // (predictions/page.tsx); this button is the fallback if that failed.
  async function applyFreeRound() {
    setBusy(true);
    setError(null);
    const { error: rpcError } = await createClient().rpc("use_free_round", { p_round_id: roundId });
    setBusy(false);
    if (rpcError) {
      setError("משהו השתבש, נסו שוב.");
      return;
    }
    window.dispatchEvent(new Event(PARTICIPATION_CHANGED));
  }

  return (
    <section className="flex w-full max-w-md flex-col gap-3 rounded-2xl border border-[#B9D3C1] bg-green-50 p-4">
      <div className="flex flex-col gap-1">
        <span className="text-[15px] font-extrabold text-[#14512D]">
          {onFreeRound
            ? "המחזור הזה על חשבון סיבוב חינם 🎁"
            : freeLeft === 1
            ? "יש לך סיבוב חינם 🎁"
            : `נשארו לך עוד ${freeLeft} סיבובי חינם 🎁`}
        </span>
        <span className="text-[13px] text-[#2E5A3C]">
          {onFreeRound
            ? freeLeft > 0
              ? `אחרי המחזור הזה נשארו לך עוד ${freeRoundsText(freeLeft)}.`
              : "בלי תשלום בפייבוקס. בהצלחה!"
            : status === "waiting"
            ? "המחזור הזה בלי תשלום. אשרו ותיכנסו מיד."
            : "שלחו ניחושים, והמחזור הזה בלי תשלום."}
        </span>
      </div>
      {!onFreeRound && status === "waiting" && (
        <>
          <button
            type="button"
            onClick={applyFreeRound}
            disabled={busy}
            className="inline-flex min-h-10 items-center justify-center rounded-xl bg-pitch-800 px-4 text-sm font-bold text-chalk disabled:opacity-60"
          >
            {busy ? "מאשר..." : "שימוש בסיבוב חינם"}
          </button>
          {error && <span className="text-center text-xs font-semibold text-danger">{error}</span>}
        </>
      )}
    </section>
  );
}

// "I already sent": approves the caller right away (confirm_my_payment in
// add-self-confirm-payment.sql). The manager sees who confirmed themselves.
export function useConfirmPaid(roundId: string, onDone?: (status: string | null) => void) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function confirm() {
    setBusy(true);
    setError(null);
    const { data, error: rpcError } = await createClient().rpc("confirm_my_payment", { p_round_id: roundId });
    setBusy(false);
    if (rpcError) {
      setError("משהו השתבש, נסו שוב.");
      return false;
    }
    window.dispatchEvent(new Event(PARTICIPATION_CHANGED));
    onDone?.((data as string | null) ?? null);
    return true;
  }

  return { confirm, busy, error };
}

export function ConfirmPaidButton({ roundId, onDone }: { roundId: string; onDone?: (status: string | null) => void }) {
  const { confirm, busy, error } = useConfirmPaid(roundId, onDone);

  return (
    <>
      <button
        type="button"
        onClick={confirm}
        disabled={busy}
        className="inline-flex min-h-10 items-center justify-center rounded-xl border-[1.5px] border-pitch-600 bg-white px-4 text-sm font-bold text-pitch-800 disabled:opacity-60"
      >
        {busy ? "מאשר..." : "כבר שלחתי ✓"}
      </button>
      {error && <span className="text-center text-xs font-semibold text-danger">{error}</span>}
    </>
  );
}
