"use client";

import { useRef, useState, type ReactNode } from "react";
import { asApiError, type ApiError } from "@/lib/api";
import { FormError } from "./states";
import { buttonClass, type Variant } from "./ui";

// 押すと、その場で確かめる小さな画面（ダイアログ）を出すボタン。
// 止める・消す・まとめて印を付ける、のような戻しにくい操作の前に使う。入力欄を中に置けば、小さな入力の画面にもなる。
// onConfirm が失敗したら（API のエラー）、閉じずに理由を中に出す。成功したら閉じる。
export default function ConfirmButton({
  label,
  variant = "primary",
  full,
  title,
  children,
  confirmLabel,
  confirmVariant = "primary",
  onConfirm,
  onOpen,
  errorFields,
  disabled,
}: {
  label: ReactNode;
  variant?: Variant;
  full?: boolean;
  title: string;
  children: ReactNode | ((error: ApiError | null) => ReactNode); // 関数にすると、失敗の理由を受け取って入力欄の下に出せる
  confirmLabel: string;
  confirmVariant?: Variant;
  onConfirm?: () => void | Promise<void>;
  onOpen?: () => void;
  errorFields?: string[]; // 中の入力欄の下に出す項目（ここに書いた項目は、上のまとめには出さない）
  disabled?: boolean;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const open = () => {
    setError(null);
    onOpen?.();
    ref.current?.showModal();
  };
  const confirm = async () => {
    setBusy(true);
    setError(null);
    try {
      await onConfirm?.();
      ref.current?.close();
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <>
      <button type="button" className={`${buttonClass(variant, full)} disabled:opacity-50`} onClick={open} disabled={disabled}>
        {label}
      </button>
      <dialog ref={ref} aria-label={title} className="m-auto w-[calc(100%-2rem)] max-w-[520px] rounded-xl border border-line bg-surface p-5 text-left text-sm font-normal whitespace-normal text-ink backdrop:bg-ink/40 md:p-6">
        <h2 className="text-[15px] font-bold">{title}</h2>
        <div className="mt-3 space-y-2">{typeof children === "function" ? children(error) : children}</div>
        {error && <div className="mt-3"><FormError error={error} fields={errorFields} /></div>}
        <div className="mt-5 flex justify-end gap-2">
          <button type="button" className={buttonClass("secondary")} onClick={() => ref.current?.close()} disabled={busy}>やめる</button>
          <button type="button" className={`${buttonClass(confirmVariant)} disabled:opacity-50`} onClick={confirm} disabled={busy}>
            {busy ? "送っています…" : confirmLabel}
          </button>
        </div>
      </dialog>
    </>
  );
}
