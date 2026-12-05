"use client";

// 新しく作る。作れる種類だけを出す（GET /circles/:circle_id/document_kinds）。
// 報告書・会計報告は「報告を作れる行事」（GET events?reportable=true：申請が確定ずみで、報告がまだ）から選んで、event_id つきで作る。
// その行事の報告書が既にあれば、API はそれを返す（200）ので、そのまま続きの入力画面へ移る。
import { useState } from "react";
import { useRouter } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import { ErrorView, FormError, Loading } from "@/components/states";
import { Badge, Button, Note, PageHeader } from "@/components/ui";
import { ApiError, api, asApiError } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import { type DocumentDetail, type DocumentKindSummary, type EventItem } from "@/lib/documents";
import { formatDateTime } from "@/lib/format";
import type { Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 報告書のように、申請が確定した行事からだけ作る種類（定義ファイルの event: confirmed）。一覧の API が event を返さないので、名前で決める
const FROM_EVENT = new Set(["event_report"]);

export default function NewDocumentPage() {
  const circle = useCircle();
  const router = useRouter();
  const base = `/circles/${circle.id}`;
  const kinds = useApi<{ document_kinds: DocumentKindSummary[] }>(`${base}/document_kinds`);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<ApiError | null>(null);
  const suspended = circle.circle?.status === "inactive";

  if (kinds.error) return <ErrorView error={kinds.error} retry={kinds.reload} />;
  if (!kinds.data) return <Loading />;

  const create = async (kind: string, eventId?: string) => {
    const result = await api<{ document: DocumentDetail }>("POST", `${base}/documents`, { kind, event_id: eventId });
    router.push(`/documents/${result.document.id}/edit`);
  };
  const createNow = async (kind: string) => {
    setBusy(kind);
    setError(null);
    try {
      await create(kind);
    } catch (e) {
      setError(asApiError(e));
      setBusy(null);
    }
  };

  return (
    <>
      <PageHeader title="新しく作る" sub="作る書類の種類を選びます。作れない種類は表示されません。" />
      <FormError error={error} />
      <div className="grid gap-3 md:grid-cols-3 md:gap-5">
        {kinds.data.document_kinds.map((k) => (
          <section key={k.kind} className="flex flex-col gap-2 rounded-[10px] border border-line bg-surface p-4 md:gap-3 md:px-6 md:py-5">
            <span><Badge tone={k.who_can_create === "admin" ? "info" : "neutral"}>{k.who_can_create === "admin" ? "部長・副部長だけ" : "だれでも作れる"}</Badge></span>
            <h2 className="text-[15px] font-bold md:text-lg">{k.name}</h2>
            <p className="flex-1 text-xs text-sub md:text-sm">{k.description}</p>
            <span>
              {FROM_EVENT.has(k.kind) ? (
                <ReportButton kind={k} base={base} disabled={suspended} onCreate={(eventId) => create(k.kind, eventId)} />
              ) : (
                <Button variant="secondary" onClick={() => createNow(k.kind)} disabled={suspended || busy !== null}>{busy === k.kind ? "作っています…" : "作る"}</Button>
              )}
            </span>
          </section>
        ))}
      </div>
      {suspended && <Note>このサークルは止まっているので、新しく作れません。</Note>}
    </>
  );
}

// 報告書：行事を選んでから作る
function ReportButton({ kind, base, disabled, onCreate }: { kind: DocumentKindSummary; base: string; disabled: boolean; onCreate: (eventId: string) => Promise<void> }) {
  const [open, setOpen] = useState(false);
  const events = useApi<{ events: EventItem[] } & Paged>(open ? `${base}/events?reportable=true&per=100` : null);
  const [eventId, setEventId] = useState("");
  return (
    <ConfirmButton label="行事を選んで作る" variant="secondary" disabled={disabled} title={`${kind.name}を作る`} confirmLabel="作る" errorFields={["event_id"]}
      onOpen={() => { setOpen(true); setEventId(""); events.reload(); }}
      onConfirm={async () => {
        if (!eventId) throw new ApiError(422, "blank", "報告する行事を選んでください");
        await onCreate(eventId);
      }}>
      {(error) => (
        <>
          <p>報告する行事を選びます。申請が確定していて、報告がまだの行事だけが出ます。</p>
          {events.error && <FormError error={events.error} />}
          {!events.data && !events.error && <Loading />}
          {events.data && events.data.events.length === 0 && (
            <p className="rounded-lg bg-bg px-3.5 py-3 text-sub">報告を作れる行事がありません。行事の申請を確定すると、ここに出ます。書きかけの報告書は、書類の一覧から開けます。</p>
          )}
          {events.data && events.data.events.length > 0 && (
            <fieldset className="space-y-1.5">
              <legend className="sr-only">行事</legend>
              {events.data.events.map((e) => (
                <label key={e.id} className={`flex gap-2.5 rounded-lg border px-3.5 py-2.5 ${eventId === e.id ? "border-primary bg-primary-soft" : "border-line"}`}>
                  <input type="radio" name="event" checked={eventId === e.id} onChange={() => setEventId(e.id)} className="mt-1 size-4 accent-primary" />
                  <span>
                    <span className="block font-medium">{e.name || "（行事名なし）"}</span>
                    <span className="block text-xs text-sub">
                      {e.start_at ? `${formatDateTime(e.start_at)}〜${e.end_at ? formatDateTime(e.end_at).slice(5) : ""}` : "日時なし"}
                      {e.application?.confirmed_at ? ` ・ 申請の確定 ${formatDateTime(e.application.confirmed_at).slice(0, 10)}` : ""}
                    </span>
                  </span>
                </label>
              ))}
            </fieldset>
          )}
          {error?.details.some((d) => d.field === "event_id") && <p className="text-xs text-danger">{error.details.find((d) => d.field === "event_id")?.message}</p>}
          <Note>報告書は行事1つに1つです。申請のときの行事名・日時・場所・参加人数・予算が、最初から入ります。</Note>
        </>
      )}
    </ConfirmButton>
  );
}
