"use client";

// 履歴。版の一覧（GET /documents/:id/versions）と、2つの版の違い（GET .../versions/:number/diff?from=n）。
// - 違いは書類の内容を全部並べ、変わった行に色と ＋／− を付ける。「変わった所だけ」にも切り替えられる。
// - 版に戻す（POST .../versions/:number/revert）は管理者だけ。確定ずみの書類は、先に確定を取り消す（permissions.revert で決める）。
// - 確定の版は、その版の PDF を出せる。複製は行事の申請だけ（permissions.duplicate）。
import { useState } from "react";
import { useParams } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import { ConfirmedNotice, SuspendedNotice } from "@/components/documents/DocumentNotices";
import DiffView, { diffCounts } from "@/components/documents/DiffView";
import DuplicateButton from "@/components/documents/DuplicateButton";
import PdfButtons from "@/components/documents/PdfButtons";
import { ErrorView, Loading } from "@/components/states";
import { Badge, Button, Callout, Card, Note, PageHeader } from "@/components/ui";
import { api, query } from "@/lib/api";
import { useDocumentCircle } from "@/lib/circle";
import { versionKindLabel, type DiffResult, type DocumentDetail, type VersionSummary } from "@/lib/documents";
import { formatDateTime } from "@/lib/format";
import type { Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

export default function HistoryPage() {
  const { id } = useParams<{ id: string }>();
  const doc = useApi<{ document: DocumentDetail }>(`/documents/${id}`);
  useDocumentCircle(doc.data?.document.circle_id);
  const versions = useApi<{ versions: VersionSummary[] } & Paged>(`/documents/${id}/versions?per=200`);
  const [picked, setPicked] = useState<number | null>(null);
  const [from, setFrom] = useState<number | null>(null);
  const [onlyChanged, setOnlyChanged] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  const list = versions.data?.versions ?? [];
  const latest = list[0]?.number ?? 0;
  const number = picked ?? latest;
  const base = from ?? number - 1;
  const diff = useApi<{ diff: DiffResult }>(number ? `/documents/${id}/versions/${number}/diff${query({ from: base })}` : null, { keepPrevious: true });

  const error = doc.error ?? versions.error ?? diff.error;
  if (error) return <ErrorView error={error} retry={() => { doc.reload(); versions.reload(); diff.reload(); }} />;
  if (!doc.data || !versions.data) return <Loading />;
  const document = doc.data.document;
  const p = document.permissions;

  const pick = (n: number) => { setPicked(n); setFrom(null); };
  const revert = async () => {
    await api("POST", `/documents/${id}/versions/${number}/revert`);
    setNotice(`版 ${number} に戻しました（版 ${latest + 1} ができました）。`);
    setPicked(null);
    setFrom(null);
    doc.reload();
    versions.reload();
  };

  const counts = diff.data ? diffCounts(diff.data.diff) : null;
  const pickedVersion = list.find((v) => v.number === number);

  return (
    <>
      <PageHeader title="履歴" sub={`${document.title} ・ ${document.kind_name ?? document.kind}`}>
        <Button variant="secondary" href={`/documents/${id}/${document.status === "confirmed" ? "confirm" : "edit"}`}>書類に戻る</Button>
      </PageHeader>
      <SuspendedNotice document={document} />
      {notice && <Callout tone="success" role="status">{notice}</Callout>}
      <ConfirmedNotice document={document} />

      {list.length === 0 ? (
        <Card><p className="text-sub">まだ版がありません。入力画面で「保存」を押すと、版 1 ができます。</p></Card>
      ) : (
        <div className="grid gap-4 md:grid-cols-[340px_1fr] md:gap-6">
          <div className="space-y-3 md:self-start">
            <ol className="space-y-0.5 rounded-[10px] border border-line bg-surface p-1.5 md:p-2">
              {list.map((v) => (
                <li key={v.number}>
                  <button type="button" onClick={() => pick(v.number)} aria-current={v.number === number || undefined}
                    className={`w-full rounded-lg px-3 py-2.5 text-left ${v.number === number ? "bg-primary-soft" : ""}`}>
                    <span className="flex items-center gap-2">
                      <span className="font-medium">版 {v.number}</span>
                      <Badge tone={v.kind === "confirm" ? "success" : "neutral"}>{versionKindLabel[v.kind]}</Badge>
                      {v.number === latest && <Badge tone="info">最新</Badge>}
                    </span>
                    <span className="block">{v.message || <span className="text-sub">（メモなし）</span>}</span>
                    <span className="block text-xs text-sub">{formatDateTime(v.created_at)} ・ {v.author_name ?? "—"} ・ 様式 {v.template_set}</span>
                  </button>
                </li>
              ))}
            </ol>
            {versions.data.total > list.length && <Note>{versions.data.total} 件のうち、新しい {list.length} 件を出しています。</Note>}
            {p.duplicate && <DuplicateButton document={document} full />}
          </div>

          <Card
            title={base > 0 ? `版 ${base} → 版 ${number} の違い` : `版 ${number} の内容`}
            action={
              p.revert && number !== latest ? (
                <ConfirmButton label={`版 ${number} に戻す`} variant="secondary" title={`版 ${number} に戻しますか`} confirmLabel="戻す" onConfirm={revert}>
                  <p>版 {number} の内容を写した版 {latest + 1} を作ります。今までの版は消えず、履歴に残ります。</p>
                  <Note>だれかの書きかけ（自動保存の控え）がある間は戻せません。自分の書きかけは消えます。</Note>
                </ConfirmButton>
              ) : undefined
            }
          >
            <div className="flex flex-wrap items-center gap-2">
              {counts && <><Badge tone="success">＋ {counts.plus} 行</Badge><Badge tone="danger">− {counts.minus} 行</Badge></>}
              <label className="flex items-center gap-1.5 text-sm">
                <span className="text-xs text-sub">比べる元</span>
                <select value={base} onChange={(e) => setFrom(Number(e.target.value))} className="rounded-md border border-line bg-surface px-2 py-1 text-sm">
                  <option value={0}>なし（全部が増えた）</option>
                  {list.filter((v) => v.number !== number).map((v) => <option key={v.number} value={v.number}>版 {v.number}</option>)}
                </select>
              </label>
              <span className="flex-1" />
              <div role="group" aria-label="出し方" className="flex overflow-hidden rounded-md border border-line text-sm">
                <button type="button" onClick={() => setOnlyChanged(false)} aria-pressed={!onlyChanged} className={`px-3 py-1.5 ${!onlyChanged ? "bg-primary-soft text-primary" : ""}`}>全部を表示</button>
                <button type="button" onClick={() => setOnlyChanged(true)} aria-pressed={onlyChanged} className={`border-l border-line px-3 py-1.5 ${onlyChanged ? "bg-primary-soft text-primary" : ""}`}>変わった所だけ</button>
              </div>
            </div>
            <Note>書類の内容を全部並べています。色の付いた行が、比べる元から変わった所です（＋ 増えた、− 消えた）。</Note>
            {diff.data ? <DiffView diff={diff.data.diff} onlyChanged={onlyChanged} /> : <Loading />}
            {pickedVersion?.kind === "confirm" && (
              <div className="border-t border-line pt-3">
                <Note>この版（確定）の PDF</Note>
                <div className="mt-1.5"><PdfButtons documentId={id} version={pickedVersion.number} /></div>
              </div>
            )}
            {!p.revert && p.unconfirm && <Note>確定ずみの書類は戻せません。戻すときは、先に「確認して確定」の画面で確定を取り消してください。</Note>}
            {!p.unconfirm && !p.revert && <Note>版に戻すのは、部長・副部長と全体の管理者だけができます。戻すと、その内容で新しい版が 1 つ増えます。</Note>}
          </Card>
        </div>
      )}
    </>
  );
}
