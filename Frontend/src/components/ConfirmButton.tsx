"use client";

import { useRef, type ReactNode } from "react";
import { buttonClass, type Variant } from "./ui";

// 押すと、その場で確かめる小さな画面（ダイアログ）を出すボタン。
// 止める・消す・まとめて印を付ける、のような戻しにくい操作の前に使う。
export default function ConfirmButton({
  label,
  variant = "primary",
  full,
  title,
  children,
  confirmLabel,
  confirmVariant = "primary",
  onConfirm,
}: {
  label: ReactNode;
  variant?: Variant;
  full?: boolean;
  title: string;
  children: ReactNode;
  confirmLabel: string;
  confirmVariant?: Variant;
  onConfirm?: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const close = () => ref.current?.close();
  return (
    <>
      <button type="button" className={buttonClass(variant, full)} onClick={() => ref.current?.showModal()}>
        {label}
      </button>
      <dialog ref={ref} aria-label={title} className="m-auto w-[calc(100%-2rem)] max-w-[520px] rounded-xl border border-line bg-surface p-5 text-left text-sm font-normal whitespace-normal text-ink backdrop:bg-ink/40 md:p-6">
        <h2 className="text-[15px] font-bold">{title}</h2>
        <div className="mt-3 space-y-2">{children}</div>
        <div className="mt-5 flex justify-end gap-2">
          <button type="button" className={buttonClass("secondary")} onClick={close}>やめる</button>
          <button type="button" className={buttonClass(confirmVariant)} onClick={() => { onConfirm?.(); close(); }}>
            {confirmLabel}
          </button>
        </div>
      </dialog>
    </>
  );
}
