"use client";

// 書類の画面の上に出す知らせ（止まっているサークル、確定ずみ、下書きの版の切り替え）。入力・確認・履歴で同じものを出す。
import { formatDateTime, personName } from "@/lib/format";
import type { DocumentDetail } from "@/lib/documents";
import { Button, Callout } from "../ui";

export function SuspendedNotice({ document }: { document: DocumentDetail }) {
  if (document.permissions.read_only_reason !== "circle_suspended") return null;
  return (
    <Callout>
      このサークルは止まっています。書類を読むことと PDF を出すことはできますが、直す・保存・確定・複製はできません。再開できるのは全体の管理者（執行部）です。
    </Callout>
  );
}

export function ConfirmedNotice({ document, withLink }: { document: DocumentDetail; withLink?: boolean }) {
  if (document.status !== "confirmed") return null;
  return (
    <Callout tone="primary">
      <p>この書類は確定ずみです（{formatDateTime(document.confirmed_at)}）。確定を取り消すまで直せません。</p>
      <p>直すときは、部長・副部長が「確認して確定」の画面で確定を取り消します。</p>
      {withLink && <Button variant="link" href={`/documents/${document.id}/confirm`}>確認して確定の画面へ</Button>}
    </Callout>
  );
}

// 確定していない書類が、新しい版の定義ファイル（様式）に切り替わったとき（書類のまとまりの設計 §2-6）
export function TemplateChangeNotice({ document }: { document: DocumentDetail }) {
  const change = document.template_change;
  if (!change) return null;
  const list = (items: typeof change.added) => items.map((f) => `${f.section}：${f.label}`).join("、");
  return (
    <Callout tone="primary" role="status">
      <p className="font-medium">様式が新しくなりました（{change.from} → {change.to}）</p>
      {change.note && <p className="text-sm">{change.note}</p>}
      {change.added.length > 0 && <p className="text-sm">増えた欄：{list(change.added)}</p>}
      {change.removed.length > 0 && <p className="text-sm">なくなった欄：{list(change.removed)}（書いてあった内容は、履歴の前の版に残っています）</p>}
      {change.added.length === 0 && change.removed.length === 0 && <p className="text-sm">入力する欄は変わっていません。紙の様式だけが変わりました。</p>}
      <p className="text-sm">同じ名前の欄は、そのまま引き継いでいます。次に保存か確定をすると、新しい様式で版ができます。</p>
    </Callout>
  );
}

export const autosaveWho = (document: DocumentDetail) => personName(document.autosave?.author?.name);
