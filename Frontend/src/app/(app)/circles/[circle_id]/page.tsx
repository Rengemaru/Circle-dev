"use client";

// ホーム（GET /circles/:circle_id/home）。上から、自分・やること・作成中の書類・最近の動き（画面の一覧と流れ §5）。
// 「やること」の判定は API がやる。画面は並べて、押したときの行き先を決めるだけ。
import Link from "next/link";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { SelfCard } from "@/components/CircleLinks";
import { ErrorView, FormError, Loading } from "@/components/states";
import { Badge, Button, Card, Note, PageHeader, type Tone } from "@/components/ui";
import { api, asApiError, type ApiError } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import type { DocumentDetail } from "@/lib/documents";
import { formatDate, formatDateTime, personName } from "@/lib/format";
import type { CircleHome, HomeTodo } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 押すと書類を作り、その入力画面へ進む（「作る」を押した時点で書類ができる。画面の一覧と流れ 7-1 の決定4）。
type Create = { kind: string; event_id?: string };
type TodoRow = { key: string; tone: Tone; label: string; text: string; action: string; href?: string; create?: Create };

const day = (iso: string | null) => (iso ? formatDate(iso).slice(5) : "日にち未定");

function todoRow(todo: HomeTodo, base: string): TodoRow | null {
  switch (todo.type) {
    case "event_report":
      return {
        key: `report-${todo.event.id}`, tone: "warning", label: "報告がまだ",
        text: `${todo.event.name}の報告がまだです（${day(todo.event.end_at)} に終了）`,
        ...(todo.report
          ? { action: "続きを書く", href: `/documents/${todo.report.id}/edit` }
          : { action: "報告を書く", create: { kind: "event_report", event_id: todo.event.id } }),
      };
    case "unconfirmed_application":
      return {
        key: `app-${todo.document.id}`, tone: "warning", label: "未確定",
        text: `${todo.document.title ?? "行事"}の申請が確定していません（行事は ${day(todo.start_at)}）`,
        action: "続きを書く", href: `/documents/${todo.document.id}/edit`,
      };
    case "join_requests":
      return { key: todo.type, tone: "info", label: "入部申請", text: `入部申請が ${todo.count} 件あります`, action: "部員の管理へ", href: `${base}/manage/members` };
    case "entry_forms":
      return { key: todo.type, tone: "info", label: "入部届", text: `入部届がまだの人が ${todo.count} 人います`, action: "新入部員登録届を作る", create: { kind: "new_member_registration" } };
    case "withdrawal_forms":
      return { key: todo.type, tone: "info", label: "退部届", text: `退部届がまだの人が ${todo.count} 人います`, action: "退部届を作る", create: { kind: "withdrawal_notice" } };
    default:
      return null; // 全体の管理者のやること（管理者がいないサークル）は、全体の管理の画面に出す
  }
}

export default function HomePage() {
  const circle = useCircle();
  const router = useRouter();
  const base = circle.path();
  const home = useApi<CircleHome>(`/circles/${circle.id}/home`);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<ApiError | null>(null);

  const create = async (key: string, body: Create) => {
    setBusy(key);
    setError(null);
    try {
      const result = await api<{ document: DocumentDetail }>("POST", `${base}/documents`, body);
      router.push(`/documents/${result.document.id}/edit`);
    } catch (e) {
      setError(asApiError(e));
      setBusy(null);
    }
  };

  if (home.error) return <ErrorView error={home.error} retry={home.reload} />;
  const data = home.data;
  const active = circle.circle?.status !== "inactive";
  const todos = (data?.todos ?? []).map((t) => todoRow(t, base)).filter((t): t is TodoRow => t !== null);
  // 止まっているサークルでは作れないので、作るボタンは出さない（続きを書く・見るは出す）。
  const shown = active ? todos : todos.filter((t) => !t.create);

  return (
    <>
      <PageHeader title="ホーム" sub={circle.name}>
        {active && <span className="hidden md:block"><Button href={`${base}/documents/new`}>新しく作る</Button></span>}
      </PageHeader>

      <SelfCard />

      {!data ? (
        <Loading />
      ) : (
        <div className="grid gap-4 md:grid-cols-[1fr_400px] md:gap-6">
          <div className="space-y-4">
            <Card title={<span className="flex items-center gap-2">やること {shown.length > 0 && <Badge tone="warning">{shown.length} 件</Badge>}</span>}>
              <FormError error={error} />
              {shown.length === 0 ? (
                <div className="space-y-3 py-2">
                  <p>今やることはありません。</p>
                  {active && <Button href={`${base}/documents/new`}>新しく作る</Button>}
                </div>
              ) : (
                <ul className="space-y-2.5 md:space-y-1.5">
                  {shown.map((t) => (
                    <li key={t.key} className="flex flex-col gap-1 md:flex-row md:items-center md:gap-3">
                      <span className="md:w-24"><Badge tone={t.tone}>{t.label}</Badge></span>
                      <span className="flex-1">{t.text}</span>
                      {t.href ? (
                        <Button variant="link" href={t.href}>{t.action}</Button>
                      ) : (
                        <Button variant="link" onClick={() => t.create && create(t.key, t.create)} disabled={busy !== null}>
                          {busy === t.key ? "作っています…" : t.action}
                        </Button>
                      )}
                    </li>
                  ))}
                </ul>
              )}
            </Card>

            <Card title="作成中の書類" action={<Button variant="link" href={`${base}/documents`}>すべての書類を見る</Button>}>
              {data.drafts.length === 0 && <p className="text-sub">作成中の書類はありません。</p>}
              {data.drafts.map((d) => (
                <div key={d.id} className="flex flex-col gap-1.5 md:flex-row md:items-center md:justify-between">
                  <div>
                    <div className="font-medium">{d.title}</div>
                    <div className="text-xs text-sub">{d.kind_name ?? d.kind} ・ {formatDateTime(d.updated_at)} に更新 ・ 作成 {personName(d.created_by?.name)}</div>
                  </div>
                  <span><Button variant="secondary" href={`/documents/${d.id}/edit`}>{active ? "続きを書く" : "見る"}</Button></span>
                </div>
              ))}
              {data.drafts_total > data.drafts.length && <Note>作成中の書類は全部で {data.drafts_total} 件です。新しい {data.drafts.length} 件だけ出しています。</Note>}
            </Card>
          </div>

          <Card title="最近の動き" className="self-start">
            {data.recent_activity.length === 0 && <p className="text-sub">まだ動きはありません。</p>}
            {data.recent_activity.map((a) => (
              <Link key={`${a.document.id}-${a.number}`} href={`/documents/${a.document.id}/history`} className="block py-1 md:py-0">
                <div>{personName(a.author.name)} が「{a.document.title ?? a.document.kind_name}」を{a.kind === "confirm" ? "確定" : "保存"}</div>
                <div className="text-xs text-sub">{formatDateTime(a.created_at)} ・ 版 {a.number}{a.message ? ` ・ ${a.message}` : ""}</div>
              </Link>
            ))}
            <Note>直近の 4 件だけ出します。くわしくは各書類の履歴で見られます。</Note>
          </Card>
        </div>
      )}
    </>
  );
}
