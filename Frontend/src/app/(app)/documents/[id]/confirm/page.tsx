"use client";

// 確認して確定。
// - 入力もれ（GET /documents/:id の missing）があるうちは確定できない（開発者の決定・2026-12-05）。入力画面のその場所へのリンクを出す。
// - 確定は POST /documents/:id/versions（kind: confirm）。送る内容は今の内容（自分の控え → 最後の版）。
//   自分の控えの元の版が古い（autosave.outdated）ときは確定できない（409）。入力の画面で、読み込むか保存し直すかを選んでもらう。
// - 部長・副部長と全体の管理者にだけ「確定を取り消す」「書類を消す」を出す（確定ずみは先に取り消す）。出すかどうかは permissions で決める。
// - 確定の後は、紙で出すことだけを伝える（提出はシステムの外）。
import { useState } from "react";
import { useParams, useRouter } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import { ConfirmedNotice, SuspendedNotice, TemplateChangeNotice, autosaveWho } from "@/components/documents/DocumentNotices";
import DuplicateButton from "@/components/documents/DuplicateButton";
import FieldValue from "@/components/documents/FieldValue";
import PdfButtons from "@/components/documents/PdfButtons";
import { ErrorView, Loading } from "@/components/states";
import { Badge, Button, Callout, Card, Note, PageHeader } from "@/components/ui";
import { api } from "@/lib/api";
import { matches, outputsOf, sectionAnchor, sectionIndexByTitle, type DocumentDetail } from "@/lib/documents";
import { formatDateTime } from "@/lib/format";
import { useDocument } from "@/lib/useDocument";

// 提出はシステムの外。確定の後に、紙で出すことだけを伝える。
const howToSubmit = "PDF を印刷して、学生課に出してください。提出はこのシステムでは記録しません。";

const memoField = (memo: string, setMemo: (v: string) => void) => (
  <label className="block">
    <span className="mb-1.5 block text-xs text-sub">一言メモ（空でもよい）</span>
    <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={200} className="min-h-11 w-full rounded-md border border-line px-3 py-2 text-sm md:min-h-0" />
  </label>
);

export default function ConfirmPage() {
  const { id } = useParams<{ id: string }>();
  const router = useRouter();
  const { document, definition, error, reload } = useDocument(id);
  const [memo, setMemo] = useState("");
  const [notice, setNotice] = useState<string | null>(null);
  if (error) return <ErrorView error={error} retry={reload} />;
  if (!document || !definition) return <Loading />;

  const p = document.permissions;
  const confirmed = document.status === "confirmed";
  const values = document.content;
  const missing = document.missing;
  const missingNames = new Set(missing.map((m) => m.field));
  const missingSections = new Set(missing.map((m) => m.section));
  const byOther = p.read_only_reason === "editing_by_other";
  const outdated = !confirmed && !!document.autosave?.mine && document.autosave.outdated;
  const outputs = outputsOf(definition, values);
  const list = `/circles/${document.circle_id}/documents`;
  const edit = (section: string) => `/documents/${id}/edit#${sectionAnchor(Math.max(0, sectionIndexByTitle(definition, section)))}`;
  const back = confirmed ? <Button href={list} variant="secondary" full>書類の一覧に戻る</Button> : <Button variant="secondary" href={`/documents/${id}/edit`} full>入力に戻る</Button>;
  const sections = definition.sections.filter((s) => matches(s.when, values));

  const confirm = async () => {
    await api<{ document: DocumentDetail }>("POST", `/documents/${id}/versions`, { kind: "confirm", base_version: document.version, message: memo });
    setNotice("確定しました。");
    reload();
  };
  const unconfirm = async () => {
    await api("POST", `/documents/${id}/unconfirm`, { message: memo || undefined });
    setNotice("確定を取り消しました。また直せます。");
    reload();
  };
  const remove = async () => {
    await api("DELETE", `/documents/${id}`);
    router.push(list);
  };

  const cannotConfirm = !confirmed && (missing.length > 0 || byOther || outdated || !p.confirm);

  return (
    <>
      <PageHeader title="確認して確定" sub={`${document.title} ・ ${document.kind_name ?? document.kind}${document.version ? ` ・ 版 ${document.version}` : ""}`}>
        <span className="hidden items-center gap-2 md:flex">
          <Button variant="link" href={`/documents/${id}/history`}>履歴</Button>
          {back}
        </span>
      </PageHeader>
      <SuspendedNotice document={document} />
      {notice && <Callout tone="success" role="status">{notice}</Callout>}
      <ConfirmedNotice document={document} />
      <TemplateChangeNotice document={document} />
      {byOther && (
        <Callout>
          {autosaveWho(document)}さんが編集中です（自動保存 {formatDateTime(document.autosave?.at)}）。ここに出ているのは{autosaveWho(document)}さんの書きかけです。
          {autosaveWho(document)}さんが保存するか、入力画面で引き継ぐまで、確定できません。
        </Callout>
      )}
      {outdated && (
        <Callout tone="danger" role="alert">
          <p className="font-medium">あなたの書きかけは版 {document.autosave?.base_version} から書き始めたものです。その後に版 {document.version} が保存されました</p>
          <p className="text-sm">このままでは確定できません。入力の画面で、変わった所を見て「最新の版を読み込む」か「自分の入力で保存し直す」を選んでください。</p>
          <div className="mt-2"><Button variant="secondary" href={`/documents/${id}/edit`}>入力の画面へ</Button></div>
        </Callout>
      )}
      {!outdated && !confirmed && document.content_source === "autosave" && document.autosave?.mine && (
        <Note>あなたの書きかけ（自動保存 {formatDateTime(document.autosave.at)}）の内容を出しています。確定すると、この内容で版ができます。</Note>
      )}

      <div className="grid gap-4 md:grid-cols-[1fr_340px] md:gap-6">
        <div className="min-w-0 space-y-4">
          {!confirmed && missing.length > 0 && (
            <Callout>
              <p>入力もれが {missing.length} つあります。入力もれがあるうちは確定できません（保存はできます）。</p>
              <ul className="mt-1">
                {missing.map((m) => (
                  <li key={m.field} className="flex flex-wrap items-center gap-x-3">
                    <span>{m.section}：{m.label}</span>
                    {p.edit && !byOther && <Button variant="link" href={edit(m.section)}>直しに行く</Button>}
                  </li>
                ))}
              </ul>
            </Callout>
          )}
          {sections.map((s) => (
            <Card
              key={s.title}
              title={<span className="flex items-center gap-2">{s.title}{!confirmed && missingSections.has(s.title) && <Badge tone="warning">入力もれ</Badge>}</span>}
              action={p.edit && !byOther ? <Button variant="link" href={edit(s.title)}>編集</Button> : undefined}
            >
              <dl className="space-y-2">
                {s.fields.map((f) => <FieldValue key={f.key} field={f} values={values} missing={confirmed ? new Set() : missingNames} />)}
              </dl>
            </Card>
          ))}
        </div>

        <div className="space-y-3 md:sticky md:top-4 md:self-start">
          <Card title={<span className="flex items-center gap-2">出てくる PDF{confirmed && <Badge tone="success">確定ずみ</Badge>}</span>}>
            {outputs.map((o) => (
              <div key={o.title} className="flex justify-between gap-3">
                <span>{o.title}</span>
                <span className="shrink-0 text-xs text-sub">{o.sheets} 枚</span>
              </div>
            ))}
            {confirmed ? (
              <>
                <PdfButtons documentId={id} full />
                <Callout tone="primary">{howToSubmit}</Callout>
              </>
            ) : (
              <>
                <ConfirmButton label="確定する" full title="確定しますか" confirmLabel="確定する" disabled={cannotConfirm} onOpen={() => setMemo("")} onConfirm={confirm}>
                  <p>今の内容で確定します。出てくる PDF は {outputs.length} 種類です。</p>
                  <p>確定すると、取り消すまで直せなくなります。直すときは部長・副部長が確定を取り消します。</p>
                  {memoField(memo, setMemo)}
                </ConfirmButton>
                {cannotConfirm && missing.length > 0 && <Note>入力もれを直すと、確定できるようになります。</Note>}
                {p.pdf && (
                  <div className="space-y-1.5 border-t border-line pt-3">
                    <Note>前に確定した版の PDF</Note>
                    <PdfButtons documentId={id} full />
                  </div>
                )}
                <Note>{howToSubmit}</Note>
              </>
            )}
            {p.duplicate && (
              <div className="space-y-1.5 border-t border-line pt-3">
                <DuplicateButton document={document} full />
                <Note>同じ内容で、新しい行事の申請を作ります（下書き）。</Note>
              </div>
            )}
            {(p.unconfirm || p.delete) && (
              <div className="space-y-2 border-t border-line pt-3">
                <Note>部長・副部長・全体の管理者の操作</Note>
                <div className="flex flex-wrap gap-2">
                  {p.unconfirm && (
                    <ConfirmButton label="確定を取り消す" variant="secondary" title="確定を取り消しますか" confirmLabel="確定を取り消す" onOpen={() => setMemo("")} onConfirm={unconfirm}>
                      <p>「{document.title}」（{document.kind_name}）の確定を取り消します。</p>
                      <p>同じ内容で保存の版が 1 つ増え、また直せるようになります。確定したときの動き（届の印など）も元に戻ります。</p>
                      {memoField(memo, setMemo)}
                      <Note>取り消したことは操作の記録に残ります。</Note>
                    </ConfirmButton>
                  )}
                  {p.delete && (
                    <ConfirmButton label="書類を消す" variant="danger" title="書類を消しますか" confirmLabel="書類を消す" confirmVariant="danger" onConfirm={remove}>
                      <p>「{document.title}」（{document.kind_name}）を、履歴ごと消します。</p>
                      <p>消すと元に戻せません。</p>
                      <Note>消したことは操作の記録に残ります。</Note>
                    </ConfirmButton>
                  )}
                </div>
                {p.unconfirm && <Note>確定ずみの書類は消せません。消すときは、先に確定を取り消してください。</Note>}
              </div>
            )}
          </Card>
          <div className="space-y-2 md:hidden">
            {back}
            <Button variant="link" href={`/documents/${id}/history`}>履歴</Button>
          </div>
        </div>
      </div>
    </>
  );
}
