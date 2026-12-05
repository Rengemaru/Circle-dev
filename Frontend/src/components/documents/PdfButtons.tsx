"use client";

// 確定した版の PDF を開く・保存する（GET /documents/:id/pdf?version=n。保存せず、その場で作る）。
// 「開く」は新しいタブで見せる。「保存する」はファイルとして落とす（API が attachment で返す）。
import { useState } from "react";
import { ApiError } from "@/lib/api";
import { pdfPath } from "@/lib/documents";
import { FormError } from "../states";
import { buttonClass } from "../ui";

export default function PdfButtons({ documentId, version, full }: { documentId: string; version?: number; full?: boolean }) {
  const [error, setError] = useState<ApiError | null>(null);
  const [busy, setBusy] = useState(false);
  const open = async () => {
    setError(null);
    setBusy(true);
    // ポップアップを止められないよう、押した時点でタブを開いておき、PDF ができたら差し替える
    const tab = window.open("", "_blank");
    try {
      const response = await fetch(pdfPath(documentId, version), { credentials: "same-origin" });
      if (!response.ok) {
        const json = await response.json().catch(() => null);
        throw new ApiError(response.status, json?.error?.code ?? "unknown", json?.error?.message ?? `PDF を作れませんでした（${response.status}）`, json?.error?.details ?? []);
      }
      const url = URL.createObjectURL(await response.blob());
      if (tab) tab.location.href = url;
      else window.location.assign(url);
    } catch (e) {
      tab?.close();
      setError(e instanceof ApiError ? e : new ApiError(0, "network", "通信に失敗しました。もう一度試してください。"));
    } finally {
      setBusy(false);
    }
  };
  return (
    <div className="space-y-2">
      <div className={`flex gap-2 ${full ? "flex-col" : "flex-wrap"}`}>
        <button type="button" className={`${buttonClass("primary", full)} disabled:opacity-50`} onClick={open} disabled={busy}>{busy ? "PDF を作っています…" : "PDF を開く"}</button>
        <a href={pdfPath(documentId, version)} download className={buttonClass("secondary", full)}>PDF を保存する</a>
      </div>
      <FormError error={error} />
    </div>
  );
}
