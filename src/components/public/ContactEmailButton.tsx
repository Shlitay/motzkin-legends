"use client";

import { useState } from "react";

// The address is put together only when someone taps, so it never appears
// in the page's HTML for spam bots to collect (owner's request: hide it).
const PARTS = ["contact", "shlitay.com"];

export default function ContactEmailButton() {
  const [shown, setShown] = useState<string | null>(null);
  return (
    <div className="flex flex-col items-center gap-2">
      <button
        type="button"
        onClick={() => {
          const address = PARTS.join("@");
          setShown(address);
          window.location.href = `mailto:${address}?subject=${encodeURIComponent("Prediction Legends")}`;
        }}
        className="flex h-[52px] w-full items-center justify-center rounded-full bg-pitch-800 text-base font-extrabold text-chalk"
      >
        שליחת מייל
      </button>
      {shown && (
        <span className="text-xs text-muted">
          לא נפתחה תוכנת מייל? כתבו לנו לכתובת <span dir="ltr">{shown}</span>
        </span>
      )}
    </div>
  );
}
