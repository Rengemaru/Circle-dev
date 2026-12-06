"use client";

// 複製（POST /documents/:id/duplicate）。できるのは行事の申請だけで、行事も新しく1つできる（開発者の決定・2026-12-06）。
// 出すかどうかは permissions.duplicate で決める。複製したら、新しい書類の入力画面へ移る（?duplicated=1 で「日付は空にしました」を出す）。
// 日付の欄（行事の開始・終了、提出日など）は空になる（開発者の決定・2026-12-06 TASK_23）。
import { useRouter } from "next/navigation";
import { api } from "@/lib/api";
import type { DocumentDetail, DocumentSummary } from "@/lib/documents";
import ConfirmButton from "../ConfirmButton";
import { Note, type Variant } from "../ui";

export default function DuplicateButton({ document, full, variant = "secondary" }: { document: DocumentSummary; full?: boolean; variant?: Variant }) {
  const router = useRouter();
  const duplicate = async () => {
    const result = await api<{ document: DocumentDetail }>("POST", `/documents/${document.id}/duplicate`);
    router.push(`/documents/${result.document.id}/edit?duplicated=1`);
  };
  return (
    <ConfirmButton label="複製する" variant={variant} full={full} title="複製しますか" confirmLabel="複製する" onConfirm={duplicate}>
      <p>「{document.title}」の最後の版の内容を写して、新しい行事の申請（下書き）を作ります。</p>
      <p>行事の開始・終了と提出日などの日付は空になります。新しい行事に合わせて入れてください（入れるまで確定できません）。</p>
      <Note>場所・参加者・お金・行動予定の行はそのまま写ります。参加者は今も部員の人だけ残ります。使用責任者が部員でなくなっていれば空になります。</Note>
    </ConfirmButton>
  );
}
