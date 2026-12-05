"use client";

// 入力。定義ファイルの sections から画面を組み立てる（部品は src/components/documents/FieldInput.tsx）。
//
// - 書きかけは、手を止めて少したつと自動保存の控えに置く（PUT /documents/:id/autosave。履歴には残らない）。
// - ほかの人の控えがあるときは「◯◯さんが編集中です」と出し、読むだけで開く。「引き継いで編集」で控えの持ち主が自分に変わる。
//   引き継がれた側の次の自動保存は 409 になり、その画面は読むだけになる。
// - 保存（POST /documents/:id/versions、kind: save）は見ていた版の番号（base_version）を送る。ほかの人が先に保存していたら 409 で、
//   「ほかの人が先に保存しました」と、その人が変えた所を出す。黙って上書きはしない。
// - 入力もれはその場で数え、セクションに点の印を付ける（保存はできるが、確定はできない）。
// - 422 の項目ごとの理由（枠に入らないも含む）は、その欄の下に出す。
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useParams, useRouter } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import FieldInput from "@/components/documents/FieldInput";
import { ConfirmedNotice, SuspendedNotice, TemplateChangeNotice, autosaveWho } from "@/components/documents/DocumentNotices";
import DiffView from "@/components/documents/DiffView";
import { ErrorView, FormError, Loading } from "@/components/states";
import { AutoValue, Badge, Button, Callout, Card, Note, PageHeader } from "@/components/ui";
import { api, asApiError, query, type ApiError } from "@/lib/api";
import {
  fieldOwns, matches, missingOf, sectionAnchor, sourceLabel,
  type Content, type Definition, type DiffResult, type DocumentDetail,
} from "@/lib/documents";
import { formatDateTime } from "@/lib/format";
import { useDocument } from "@/lib/useDocument";

const AUTOSAVE_DELAY = 2500;

type AutosaveState =
  | { kind: "idle" }
  | { kind: "pending" }
  | { kind: "saving" }
  | { kind: "saved"; at: string }
  | { kind: "failed"; error: ApiError }
  | { kind: "lost"; error: ApiError }; // ほかの人に引き継がれた・確定された

type Conflict = { base: number; latest: DocumentDetail; diff: DiffResult | null };

export default function EditPage() {
  const { id } = useParams<{ id: string }>();
  const { document, definition, error, reload } = useDocument(id);
  if (error) return <ErrorView error={error} retry={reload} />;
  if (!document || !definition) return <Loading />;
  return <Editor key={document.id} document={document} definition={definition} reload={reload} />;
}

function Editor({ document, definition, reload }: { document: DocumentDetail; definition: Definition; reload: () => void }) {
  const router = useRouter();
  // 読み直した書類が届いたら、手元の値をその内容に入れ替える
  const [local, setLocal] = useState<{ from: DocumentDetail; values: Content }>({ from: document, values: document.content });
  if (local.from !== document) setLocal({ from: document, values: document.content });
  const values = local.values;

  const [autosave, setAutosave] = useState<AutosaveState>({ kind: "idle" });
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [conflict, setConflict] = useState<Conflict | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [memo, setMemo] = useState("");
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const latest = useRef(values);
  useEffect(() => { latest.current = values; }, [values]);

  const p = document.permissions;
  const byOther = p.read_only_reason === "editing_by_other";
  const editable = p.edit && !byOther && autosave.kind !== "lost";

  const runAutosave = useCallback(async (): Promise<boolean> => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    setAutosave({ kind: "saving" });
    try {
      const result = await api<{ autosave: { at: string } }>("PUT", `/documents/${document.id}/autosave`, { content: latest.current });
      setAutosave({ kind: "saved", at: result.autosave.at });
      return true;
    } catch (e) {
      const err = asApiError(e);
      setAutosave(err.status === 409 ? { kind: "lost", error: err } : { kind: "failed", error: err });
      return false;
    }
  }, [document.id]);

  const setValue = (name: string, value: unknown) => {
    if (!editable) return;
    setLocal((s) => ({ ...s, values: { ...s.values, [name]: value } }));
    setNotice(null);
    setAutosave({ kind: "pending" });
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => void runAutosave(), AUTOSAVE_DELAY);
  };

  // 自動保存の前に画面を離れようとしたら、ブラウザに確かめてもらう
  const unsaved = autosave.kind === "pending" || autosave.kind === "saving";
  useEffect(() => {
    if (!unsaved) return;
    const warn = (e: BeforeUnloadEvent) => e.preventDefault();
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [unsaved]);
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);

  // 書きかけを控えに置いてから、確認の画面へ（確定は控えの内容で行う）
  const goConfirm = async () => {
    if (editable && unsaved && !(await runAutosave())) return;
    router.push(`/documents/${document.id}/confirm`);
  };

  const save = async (base: number) => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    try {
      const result = await api<{ document: DocumentDetail }>("POST", `/documents/${document.id}/versions`, { kind: "save", base_version: base, message: memo, content: latest.current });
      setSaveError(null);
      setConflict(null);
      setAutosave({ kind: "idle" });
      setNotice(`版 ${result.document.version} として保存しました。`);
      reload();
    } catch (e) {
      const err = asApiError(e);
      if (err.status === 422) {
        setSaveError(err);
        void runAutosave();
        return;
      }
      if (err.code === "version_conflict") {
        const fresh = await api<{ document: DocumentDetail }>("GET", `/documents/${document.id}`);
        const diff = await api<{ diff: DiffResult }>("GET", `/documents/${document.id}/versions/${fresh.document.version}/diff${query({ from: base })}`).catch(() => null);
        setConflict({ base, latest: fresh.document, diff: diff?.diff ?? null });
        setSaveError(null);
        // 画面の入力は、自分の書きかけとして控えに置いておく
        void runAutosave();
        return;
      }
      if (err.status === 409) {
        setAutosave({ kind: "lost", error: err });
        return;
      }
      throw err;
    }
  };

  // 最新の版を読み込む。自分の書きかけ（控え）が残っていると、開き直しても控えが出るので、
  // 控えを最新の版の内容で上書きしてから読み直す（控えを消す API はない）
  const loadLatest = async (version: number) => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    const latestVersion = await api<{ version: { content: Content } }>("GET", `/documents/${document.id}/versions/${version}`);
    await api("PUT", `/documents/${document.id}/autosave`, { content: latestVersion.version.content });
    setConflict(null);
    setAutosave({ kind: "idle" });
    reload();
  };

  const takeover = async () => {
    await api("PUT", `/documents/${document.id}/autosave`, { takeover: true });
    setNotice(`${autosaveWho(document)}さんの書きかけを引き継ぎました。`);
    reload();
  };

  const missing = useMemo(() => missingOf(definition, values), [definition, values]);
  const missingNames = useMemo(() => new Set(missing.map((m) => m.field)), [missing]);
  const missingSections = new Set(missing.map((m) => m.section));
  const errors = saveError?.details ?? [];
  const sections = definition.sections.map((s, i) => ({ ...s, index: i })).filter((s) => matches(s.when, values));
  const allFields = definition.sections.flatMap((s) => s.fields);
  const unowned = errors.filter((e) => !allFields.some((f) => fieldOwns(f, e.field))).map((e) => e.field);
  const errorSections = new Set(sections.filter((s) => s.fields.some((f) => errors.some((e) => fieldOwns(f, e.field)))).map((s) => s.title));
  const autos = Object.entries(definition.auto ?? {});

  const status = (() => {
    if (!editable) return "読むだけで開いています";
    switch (autosave.kind) {
      case "pending": return "書きかけ（まもなく自動保存します）";
      case "saving": return "自動保存しています…";
      case "saved": return `自動保存ずみ ${formatDateTime(autosave.at).slice(11)}（控え。履歴には残りません）`;
      case "failed": return "自動保存できませんでした";
      default:
        if (document.content_source === "autosave" && document.autosave?.mine) return `あなたの書きかけ（自動保存 ${formatDateTime(document.autosave.at)}）から開いています`;
        return document.version ? `版 ${document.version} から開いています` : "まだ保存していません";
    }
  })();

  const saveButton = (full?: boolean) => (
    <ConfirmButton label="保存" variant="secondary" full={full} title="保存しますか" confirmLabel="保存する" disabled={!editable} onOpen={() => setMemo("")} onConfirm={() => save(document.version)}>
      <p>今の内容で、版 {document.version + 1} を履歴に残します。</p>
      {missing.length > 0 && <p className="text-warning">入力もれが {missing.length} つあります。保存はできますが、確定はできません。</p>}
      <label className="block">
        <span className="mb-1.5 block text-xs text-sub">何を変えたか（一言メモ・空でもよい）</span>
        <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={200} className="min-h-11 w-full rounded-md border border-line px-3 py-2 text-sm md:min-h-0" />
      </label>
    </ConfirmButton>
  );
  const historyLink = <Button variant="link" href={`/documents/${document.id}/history`}>履歴</Button>;
  const confirmLink = <Button onClick={goConfirm} full>{document.status === "confirmed" ? "確認の画面へ" : "確認へ進む"}</Button>;

  return (
    <>
      <PageHeader title={String(values.event_name || "") || document.title} sub={`${document.kind_name ?? document.kind} ・ ${status}`}>
        <span className="hidden items-center gap-2 md:flex">{historyLink}{saveButton()}{confirmLink}</span>
      </PageHeader>

      <SuspendedNotice document={document} />
      <ConfirmedNotice document={document} />
      <TemplateChangeNotice document={document} />
      {byOther && (
        <Callout role="status">
          <p className="font-medium">{autosaveWho(document)}さんが編集中です（自動保存 {formatDateTime(document.autosave?.at)}）</p>
          <p className="text-sm">ぶつからないように、読むだけで開いています。{autosaveWho(document)}さんの書きかけが出ています。</p>
          {p.edit && (
            <div className="mt-2">
              <ConfirmButton label="引き継いで編集" title="引き継いで編集しますか" confirmLabel="引き継ぐ" onConfirm={takeover}>
                <p>{autosaveWho(document)}さんの書きかけ（自動保存の控え）を、あなたが引き継ぎます。</p>
                <p>{autosaveWho(document)}さんの画面は読むだけになり、この後の{autosaveWho(document)}さんの入力は保存されません。</p>
                <Note>同じ部屋や連絡で、{autosaveWho(document)}さんが手を止めたことを確かめてから押してください。</Note>
              </ConfirmButton>
            </div>
          )}
        </Callout>
      )}
      {autosave.kind === "lost" && (
        <Callout tone="danger" role="alert">
          <p className="font-medium">{autosave.error.code === "autosave_conflict" ? `${autosave.error.message}。編集が引き継がれました` : autosave.error.message}</p>
          <p className="text-sm">この画面は読むだけになりました。最後の自動保存より後の入力は、保存されていません。</p>
          <div className="mt-2"><Button variant="secondary" onClick={reload}>読み込み直す</Button></div>
        </Callout>
      )}
      {autosave.kind === "failed" && <FormError error={autosave.error} />}
      {notice && <Callout tone="success" role="status">{notice}</Callout>}
      {conflict && (
        <Callout tone="danger" role="alert">
          <p className="font-medium">ほかの人が先に保存しました（版 {conflict.latest.version}・{conflict.latest.updated_at ? formatDateTime(conflict.latest.updated_at) : ""}）</p>
          <p className="text-sm">あなたの入力は、まだ保存されていません（画面には残っています）。下は、あなたが開いた版 {conflict.base} から変わった所です。</p>
          {conflict.diff ? <div className="mt-2 rounded-lg bg-surface p-3"><DiffView diff={conflict.diff} onlyChanged /></div> : <p className="text-sm">違いを読めませんでした。履歴の画面で確かめてください。</p>}
          <div className="mt-3 flex flex-wrap gap-2">
            <ConfirmButton label="最新の版を読み込む" variant="secondary" title="最新の版を読み込みますか" confirmLabel="読み込む" onConfirm={() => loadLatest(conflict.latest.version)}>
              <p>版 {conflict.latest.version} の内容を読み込みます。あなたの今の入力は消えます。</p>
            </ConfirmButton>
            <ConfirmButton label="自分の入力で保存し直す" variant="danger" confirmVariant="danger" title="自分の入力で保存し直しますか" confirmLabel="保存し直す" onOpen={() => setMemo("")} onConfirm={() => save(conflict.latest.version)}>
              <p>上の違いを見たうえで、あなたの今の入力で版 {conflict.latest.version + 1} を作ります。ほかの人が変えた所は、あなたの入力で置き換わります（履歴には残ります）。</p>
              <label className="block">
                <span className="mb-1.5 block text-xs text-sub">何を変えたか（一言メモ・空でもよい）</span>
                <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={200} className="min-h-11 w-full rounded-md border border-line px-3 py-2 text-sm md:min-h-0" />
              </label>
            </ConfirmButton>
          </div>
        </Callout>
      )}
      {saveError && (
        <div role="alert" className="rounded-lg bg-danger-soft px-4 py-3 text-danger">
          <p>{saveError.message || "保存できませんでした"}。赤い欄を直してください。</p>
          <ul className="mt-1 list-disc pl-5 text-sm">
            {[...errorSections].map((title) => {
              const s = sections.find((x) => x.title === title)!;
              return <li key={title}><a className="underline" href={`#${sectionAnchor(s.index)}`}>{title}</a></li>;
            })}
          </ul>
          {unowned.length > 0 && <div className="mt-2"><FormError error={{ ...saveError, message: "そのほかの理由", details: saveError.details.filter((d) => unowned.includes(d.field)) } as ApiError} /></div>}
        </div>
      )}

      <div className="grid gap-4 md:grid-cols-[200px_1fr] md:gap-6">
        {/* スマホ幅は1行で横にスクロールする。右端を薄くして、続きがあると分かるようにする。 */}
        <div className="relative -my-1.5 min-w-0 md:sticky md:top-4 md:my-0 md:self-start">
          <nav aria-label="セクション" className="flex overflow-x-auto pr-10 md:flex-col md:gap-0.5 md:rounded-[10px] md:border md:border-line md:bg-surface md:p-2 md:pr-2">
            {sections.map((s, i) => (
              <a key={s.title} href={`#${sectionAnchor(s.index)}`} className="flex min-h-11 shrink-0 items-center pr-1.5 md:min-h-0 md:pr-0">
                <span className="flex w-full items-center justify-between gap-1.5 whitespace-nowrap rounded-full bg-surface px-2.5 py-0.5 text-xs text-sub md:rounded-md md:bg-transparent md:px-3 md:py-2 md:text-sm md:text-ink">
                  {i + 1} {s.title}
                  {errorSections.has(s.title) ? (
                    <span role="img" aria-label="直す所があります" className="size-1.5 rounded-full bg-danger" />
                  ) : missingSections.has(s.title) ? (
                    <span role="img" aria-label="入力もれがあります" className="size-1.5 rounded-full bg-warning" />
                  ) : null}
                </span>
              </a>
            ))}
          </nav>
          <div aria-hidden className="pointer-events-none absolute inset-y-0 right-0 w-12 bg-linear-to-l from-bg to-transparent md:hidden" />
        </div>

        <div className="min-w-0 space-y-4">
          {autos.length > 0 && (
            <Card title="自動で入る項目">
              <div className="grid gap-2 md:grid-cols-2">
                {autos.map(([key, source]) => (
                  <AutoValue key={key} label={sourceLabel[source] ?? key}>
                    {String(values[key] ?? values[`${key}_name`] ?? "") || <span className="text-sub">（まだありません）</span>}
                  </AutoValue>
                ))}
              </div>
              <Note>サークルの設定・役員・顧問から、保存と確定のたびに入れ直します。ここでは直せません。</Note>
            </Card>
          )}
          {sections.map((s, i) => (
            <Card
              key={s.title}
              id={sectionAnchor(s.index)}
              title={`${i + 1} ${s.title}`}
              action={missingSections.has(s.title) ? <Badge tone="warning">入力もれ</Badge> : undefined}
            >
              {s.fields.map((f) => (
                <FieldInput
                  key={f.key}
                  field={f}
                  values={values}
                  setValue={setValue}
                  errors={errors.filter((e) => fieldOwns(f, e.field))}
                  readOnly={!editable}
                  missing={missingNames}
                  circleId={document.circle_id}
                />
              ))}
            </Card>
          ))}

          <div className="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
            <Note>書きかけは自動で控えに保存されます（履歴には残りません）。「保存」を押すと、版が 1 つ履歴に残ります。入力もれがあっても保存はできますが、確定はできません。</Note>
            <div className="flex items-center gap-2">
              <span className="md:hidden">{historyLink}</span>
              {saveButton(true)}
              {confirmLink}
            </div>
          </div>
        </div>
      </div>
    </>
  );
}
