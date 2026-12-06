"use client";

// 書類の一覧（GET /circles/:circle_id/documents）。種類・状態・作った人・言葉で絞り、20 件ずつページを送る。
// 管理者だけが作れる種類は、一般の部員には API が返さない（種類の選択肢も GET document_kinds の分だけ）。
// 保存期限の年数は GET /settings（ログインした人なら誰でも読める）から出す。
// 絞り込みとページは URL（?q=&kind=&status=&author=&page=）に持つ。戻るボタンで同じ一覧に戻れる。
import { useEffect, useState } from "react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { ErrorView, Loading } from "@/components/states";
import { Actions, Badge, Button, DataList, Item, Note, PageHeader, SelectField, TextField, buttonClass } from "@/components/ui";
import { query } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import { pdfPath, statusLabel, type DocumentKindSummary, type DocumentList, type DocumentSummary, type SelectableMember } from "@/lib/documents";
import { formatDate, personName } from "@/lib/format";
import { useApi } from "@/lib/useApi";

const PER = 20;

const status = (d: DocumentSummary) => <Badge tone={d.status === "confirmed" ? "success" : "warning"}>{statusLabel[d.status]}</Badge>;
const actions = (d: DocumentSummary) =>
  d.status === "confirmed" ? (
    <Actions>
      <a href={pdfPath(d.id)} download className={buttonClass("secondary")}>PDF</a>
      <Button variant="link" href={`/documents/${d.id}/confirm`}>内容を見る</Button>
      <Button variant="link" href={`/documents/${d.id}/history`}>履歴</Button>
    </Actions>
  ) : (
    <Actions>
      <Button variant="secondary" href={`/documents/${d.id}/edit`}>続きを書く</Button>
      <Button variant="link" href={`/documents/${d.id}/confirm`}>確認</Button>
      <Button variant="link" href={`/documents/${d.id}/history`}>履歴</Button>
    </Actions>
  );

export default function DocumentsPage() {
  const circle = useCircle();
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();
  const filters = {
    q: params.get("q") ?? "",
    kind: params.get("kind") ?? "",
    status: params.get("status") ?? "",
    author_id: params.get("author") ?? "",
    page: Math.max(1, Number(params.get("page")) || 1),
  };
  const [text, setText] = useState(filters.q);
  const base = `/circles/${circle.id}`;
  const kinds = useApi<{ document_kinds: DocumentKindSummary[] }>(`${base}/document_kinds`);
  const authors = useApi<{ members: SelectableMember[] }>(`${base}/members/selectable`);
  const settings = useApi<{ settings: { retention_years: number } }>("/settings");
  const docs = useApi<DocumentList>(`${base}/documents${query({ ...filters, per: PER })}`, { keepPrevious: true });

  const go = (change: Partial<{ q: string; kind: string; status: string; author: string; page: number }>) => {
    const next = { q: filters.q, kind: filters.kind, status: filters.status, author: filters.author_id, page: 1, ...change };
    router.replace(`${pathname}${query({ ...next, page: next.page > 1 ? next.page : undefined })}`, { scroll: false });
  };
  // 言葉の検索は、打ち終わって少したってから
  useEffect(() => {
    if (text === filters.q) return;
    const t = setTimeout(() => go({ q: text }), 400);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [text]);

  if (docs.error) return <ErrorView error={docs.error} retry={docs.reload} />;
  const data = docs.data;
  const suspended = circle.circle?.status === "inactive";
  const years = settings.data?.settings.retention_years;
  const retention = years ? `最後の更新から ${years} 年たった書類は、自動で消えます。` : "保存期限を過ぎた書類は、自動で消えます。";
  const pages = data ? Math.max(1, Math.ceil(data.total / data.per)) : 1;

  return (
    <>
      <PageHeader title="書類" sub={<>{circle.name}の書類。行事の申請と報告は、同じ行事名で並びます。</>}>
        {!suspended && <span className="hidden md:block"><Button href={`${base}/documents/new`}>新しく作る</Button></span>}
      </PageHeader>
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <TextField label="行事名・書類名で探す" type="search" inputMode="search" value={text} onChange={setText} className="col-span-2 md:w-[280px]" />
        <SelectField label="書類の種類" value={filters.kind} onChange={(v) => go({ kind: v })} className="md:w-[200px]"
          options={[{ value: "", label: "すべて" }, ...(kinds.data?.document_kinds ?? []).map((k) => ({ value: k.kind, label: k.name }))]} />
        <SelectField label="状態" value={filters.status} onChange={(v) => go({ status: v })} className="md:w-[140px]"
          options={[{ value: "", label: "すべて" }, { value: "draft", label: "作成中" }, { value: "confirmed", label: "確定" }]} />
        <SelectField label="作った人" value={filters.author_id} onChange={(v) => go({ author: v })} className="col-span-2 md:w-[200px]"
          options={[{ value: "", label: "すべて" }, ...(authors.data?.members ?? []).map((m) => ({ value: m.id, label: `${personName(m.name)}（${m.student_id ?? ""}）` }))]} />
      </div>
      {!data ? <Loading /> : (
        <>
          <DataList
            rows={data.documents}
            rowKey={(d) => d.id}
            empty={filters.q || filters.kind || filters.status || filters.author_id ? "条件に合う書類はありません。" : "まだ書類がありません。「新しく作る」から作れます。"}
            columns={[
              { header: "行事名・書類名", cell: (d) => d.title },
              { header: "書類の種類", cell: (d) => d.kind_name ?? d.kind, width: "w-44" },
              { header: "状態", cell: status, width: "w-20" },
              { header: "更新日", cell: (d) => formatDate(d.updated_at), width: "w-28" },
              { header: "作った人", cell: (d) => personName(d.created_by?.name), width: "w-28" },
              { header: "操作", cell: actions, width: "w-72" },
            ]}
            card={(d) => <Item title={d.title} badges={status(d)} meta={`${d.kind_name ?? d.kind} ・ ${formatDate(d.updated_at)} ・ ${personName(d.created_by?.name)}`} actions={actions(d)} />}
          />
          <div className="flex flex-wrap items-center justify-between gap-3">
            <Note>{data.total} 件{data.total > 0 ? `のうち ${(data.page - 1) * data.per + 1}〜${Math.min(data.total, data.page * data.per)} 件目` : ""}。{retention}</Note>
            {pages > 1 && (
              <div className="flex items-center gap-2">
                <Button variant="secondary" disabled={data.page <= 1} onClick={() => go({ page: data.page - 1 })}>前へ</Button>
                <span className="text-sm text-sub">{data.page} / {pages}</span>
                <Button variant="secondary" disabled={data.page >= pages} onClick={() => go({ page: data.page + 1 })}>次へ</Button>
              </div>
            )}
          </div>
        </>
      )}
    </>
  );
}
