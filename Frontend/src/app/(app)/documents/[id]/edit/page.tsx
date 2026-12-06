"use client";

// 入力。定義ファイルの sections から画面を組み立てる（部品は src/components/documents/FieldInput.tsx）。
//
// - 書きかけは、手を止めて少したつと自動保存の控えに置く（PUT /documents/:id/autosave。履歴には残らない）。
//   どの版から書き始めたか（base_version）も送る。返事の content はサーバーが入れ直した内容（選んだ部員の学部・学科・電話番号など）で、
//   送ってから手元で変えていない欄だけ、その値に入れ替える。
// - 控えの元の版が最後の版より古い（outdated）と、保存も確定もできない（409 version_conflict、details の code は outdated）。
//   開いたとき・自動保存の返事・保存の 409 のどれで分かっても、同じ知らせ（違いと、2つの選び方）を出す。
//   「最新の版を読み込む」は控えを消す（DELETE /documents/:id/autosave）。「自分の入力で保存し直す」は、控えを最後の版に置き直してから保存する。
// - ほかの人の控えがあるときは「◯◯さんが編集中です」と出し、読むだけで開く。「引き継いで編集」で控えの持ち主が自分に変わる。
//   引き継がれた側の次の自動保存は 409 になり、その画面は読むだけになる。
// - 保存（POST /documents/:id/versions、kind: save）は見ていた版の番号（base_version）を送る。ほかの人が先に保存していたら 409 で、
//   「ほかの人が先に保存しました」と、その人が変えた所を出す。黙って上書きはしない。
// - 入力もれはその場で数え、セクションに点の印を付ける（保存はできるが、確定はできない）。
// - 422 の項目ごとの理由（枠に入らないも含む）は、その欄の下に出す。
//   自動で入る欄（details に auto: true）は部員が直せないので、欄の下ではなく上にまとめて、直し方と一緒に出す（AutoFieldErrors）。
// - 複製の直後（?duplicated=1）は、日付の欄を空にしたことを知らせる（開発者の決定・2026-12-06 TASK_23）。
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import AutoFieldErrors from "@/components/documents/AutoFieldErrors";
import FieldInput from "@/components/documents/FieldInput";
import { ConfirmedNotice, SuspendedNotice, TemplateChangeNotice, autosaveWho } from "@/components/documents/DocumentNotices";
import DiffView from "@/components/documents/DiffView";
import { ErrorView, FormError, Loading } from "@/components/states";
import { AutoValue, Badge, Button, Callout, Card, Note, PageHeader } from "@/components/ui";
import { api, asApiError, query, type ApiError } from "@/lib/api";
import {
  fieldOwns, matches, missingOf, sectionAnchor, sourceLabel,
  type AutosaveInfo, type Content, type Definition, type DiffResult, type DocumentDetail,
} from "@/lib/documents";
import { formatDateTime } from "@/lib/format";
import { useApi } from "@/lib/useApi";
import { useDocument } from "@/lib/useDocument";

const AUTOSAVE_DELAY = 2500;

type AutosaveState =
  | { kind: "idle" }
  | { kind: "pending" }
  | { kind: "saving" }
  | { kind: "saved"; at: string }
  | { kind: "failed"; error: ApiError }
  | { kind: "lost"; error: ApiError }; // ほかの人に引き継がれた・確定された

// base … 自分が書き始めた版。latest … 最後の版。outdated … 自分の控えの元の版が古い（保存の前に、ほかの人が保存した）
type Conflict = { base: number; latest: number; at: string | null; outdated: boolean };

// 書き始めた版。自分の控えから開いたときは、その控えの元の版
const startBase = (d: DocumentDetail) => (d.content_source === "autosave" && d.autosave?.mine ? d.autosave.base_version : d.version);
const openedConflict = (d: DocumentDetail): Conflict | null =>
  d.autosave?.mine && d.autosave.outdated ? { base: d.autosave.base_version, latest: d.version, at: d.updated_at, outdated: true } : null;
const fresh = (d: DocumentDetail) => ({ from: d, values: d.content, base: startBase(d), conflict: openedConflict(d) });

// 自動保存の返事（サーバーが入れ直した内容）のうち、送ってから手元で変えていない欄だけを入れ替える
const same = (a: unknown, b: unknown) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
function withServerValues(now: Content, sent: Content, server: Content): Content {
  const changed = Object.entries(server).filter(([k, v]) => !same(sent[k], v) && same(now[k], sent[k]));
  return changed.length ? { ...now, ...Object.fromEntries(changed) } : now;
}

export default function EditPage() {
  const { id } = useParams<{ id: string }>();
  const { document, definition, error, reload } = useDocument(id);
  if (error) return <ErrorView error={error} retry={reload} />;
  if (!document || !definition) return <Loading />;
  return <Editor key={document.id} document={document} definition={definition} reload={reload} />;
}

function Editor({ document, definition, reload }: { document: DocumentDetail; definition: Definition; reload: () => void }) {
  const router = useRouter();
  const duplicated = useSearchParams().get("duplicated") === "1";
  // 読み直した書類が届いたら、手元の値・書き始めた版・控えの古さの知らせを、その書類に合わせる
  const [local, setLocal] = useState(() => fresh(document));
  if (local.from !== document) setLocal(fresh(document));
  const { values, conflict } = local;
  const setConflict = (c: Conflict | null) => setLocal((s) => ({ ...s, conflict: c }));

  const [autosave, setAutosave] = useState<AutosaveState>({ kind: "idle" });
  const [saveError, setSaveError] = useState<ApiError | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [memo, setMemo] = useState("");
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const latest = useRef(values);
  useEffect(() => { latest.current = values; }, [values]);
  const baseRef = useRef(local.base);
  useEffect(() => { baseRef.current = local.base; }, [local.base]);
  const diff = useApi<{ diff: DiffResult }>(
    conflict && conflict.base > 0 && conflict.latest > conflict.base ? `/documents/${document.id}/versions/${conflict.latest}/diff${query({ from: conflict.base })}` : null,
  );

  const p = document.permissions;
  const byOther = p.read_only_reason === "editing_by_other";
  const editable = p.edit && !byOther && autosave.kind !== "lost";

  // 控えの元の版が古いと分かったとき。最後の版の番号と日時を読んで、知らせを出す（もう出ていれば、そのまま）
  const showOutdated = useCallback(async (base: number) => {
    const now = await api<{ document: DocumentDetail }>("GET", `/documents/${document.id}`).catch(() => null);
    if (!now) return;
    setLocal((s) => (s.conflict ? s : { ...s, conflict: { base, latest: now.document.version, at: now.document.updated_at, outdated: true } }));
  }, [document.id]);

  // 自動保存。base を渡すと、控えをその版から書いたものとして置き直す（「自分の入力で保存し直す」）
  const runAutosave = useCallback(async (rebase?: number): Promise<boolean> => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    setAutosave({ kind: "saving" });
    const sent = latest.current;
    const base = rebase ?? baseRef.current;
    try {
      const result = await api<{ autosave: AutosaveInfo; content: Content }>("PUT", `/documents/${document.id}/autosave`, { content: sent, base_version: base });
      setLocal((s) => ({ ...s, base: result.autosave.base_version, values: withServerValues(s.values, sent, result.content ?? {}) }));
      setAutosave({ kind: "saved", at: result.autosave.at });
      if (result.autosave.outdated) {
        void showOutdated(result.autosave.base_version);
        return false;
      }
      return true;
    } catch (e) {
      const err = asApiError(e);
      setAutosave(err.status === 409 ? { kind: "lost", error: err } : { kind: "failed", error: err });
      return false;
    }
  }, [document.id, showOutdated]);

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
        setNotice(null);
        setSaveError(err);
        void runAutosave(base);
        return;
      }
      if (err.code === "version_conflict") {
        // details の code が outdated なら、自分の控えの元の版が古い。そうでなければ、見ていた版の後にほかの人が保存した
        const outdated = err.details.find((d) => d.code === "outdated") as { base_version?: number } | undefined;
        const now = await api<{ document: DocumentDetail }>("GET", `/documents/${document.id}`);
        setConflict({ base: outdated?.base_version ?? base, latest: now.document.version, at: now.document.updated_at, outdated: !!outdated });
        setSaveError(null);
        // 画面の入力は、自分の書きかけとして控えに置いておく（元の版は変えない）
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

  // 最新の版を読み込む。自分の書きかけ（控え）を消してから読み直す（消した控えは戻せない）
  const loadLatest = async () => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    await api("DELETE", `/documents/${document.id}/autosave`);
    setConflict(null);
    setAutosave({ kind: "idle" });
    reload();
  };

  // 自分の入力で保存し直す。控えを最後の版から書いたものとして置き直してから、その版の次として保存する
  const overwrite = async (c: Conflict) => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    const result = await api<{ autosave: AutosaveInfo; content: Content }>("PUT", `/documents/${document.id}/autosave`, { content: latest.current, base_version: c.latest });
    setLocal((s) => ({ ...s, base: result.autosave.base_version }));
    await save(c.latest);
  };

  const takeover = async () => {
    await api("PUT", `/documents/${document.id}/autosave`, { takeover: true });
    setNotice(`${autosaveWho(document)}さんの書きかけを引き継ぎました。`);
    reload();
  };

  const missing = useMemo(() => missingOf(definition, values), [definition, values]);
  const missingNames = useMemo(() => new Set(missing.map((m) => m.field)), [missing]);
  const missingSections = new Set(missing.map((m) => m.section));
  const allErrors = saveError?.details ?? [];
  const errors = allErrors.filter((e) => !e.auto); // 自動で入る欄の分は AutoFieldErrors に出す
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
        if (document.content_source === "autosave" && document.autosave?.mine)
          return `あなたの書きかけ（版 ${document.autosave.base_version} から・自動保存 ${formatDateTime(document.autosave.at)}）から開いています`;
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
          {conflict.outdated ? (
            <>
              <p className="font-medium">
                この書きかけは版 {conflict.base} から書き始めたものです。その後に版 {conflict.latest} が保存されました{conflict.at ? `（${formatDateTime(conflict.at)}）` : ""}
              </p>
              <p className="text-sm">このままでは保存も確定もできません（古い版から書いた内容で、後の版を黙って上書きしないため）。あなたの書きかけは消えていません（画面と自動保存の控えに残っています）。</p>
            </>
          ) : (
            <>
              <p className="font-medium">ほかの人が先に保存しました（版 {conflict.latest}{conflict.at ? `・${formatDateTime(conflict.at)}` : ""}）</p>
              <p className="text-sm">あなたの入力は、まだ保存されていません（画面と自動保存の控えに残っています）。</p>
            </>
          )}
          {conflict.base === 0 ? (
            <p className="text-sm">あなたが書き始めたときは、まだ版がありませんでした。版 {conflict.latest} の内容は、履歴の画面で見られます。</p>
          ) : diff.data ? (
            <>
              <p className="text-sm">下は、あなたが書き始めた版 {conflict.base} から、版 {conflict.latest} で変わった所です。</p>
              <div className="mt-2 rounded-lg bg-surface p-3"><DiffView diff={diff.data.diff} onlyChanged /></div>
            </>
          ) : diff.error ? (
            <p className="text-sm">違いを読めませんでした。履歴の画面で確かめてください。</p>
          ) : diff.loading ? (
            <Loading />
          ) : null}
          <div className="mt-3 flex flex-wrap gap-2">
            <ConfirmButton label="最新の版を読み込む" variant="secondary" title="最新の版を読み込みますか" confirmLabel="読み込む" onConfirm={loadLatest}>
              <p>版 {conflict.latest} の内容を読み込みます。あなたの書きかけ（画面の入力と自動保存の控え）は消え、元に戻せません。</p>
            </ConfirmButton>
            <ConfirmButton label="自分の入力で保存し直す" variant="danger" confirmVariant="danger" title="自分の入力で保存し直しますか" confirmLabel="保存し直す" disabled={!editable} onOpen={() => setMemo("")} onConfirm={() => overwrite(conflict)}>
              <p>上の違いを見たうえで、あなたの今の入力で版 {conflict.latest + 1} を作ります。ほかの人が変えた所は、あなたの入力で置き換わります（前の版は履歴に残ります）。</p>
              <label className="block">
                <span className="mb-1.5 block text-xs text-sub">何を変えたか（一言メモ・空でもよい）</span>
                <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={200} className="min-h-11 w-full rounded-md border border-line px-3 py-2 text-sm md:min-h-0" />
              </label>
            </ConfirmButton>
          </div>
        </Callout>
      )}
      {duplicated && document.version === 1 && <DuplicatedNotice definition={definition} values={values} />}
      <AutoFieldErrors details={allErrors} />
      {saveError && (errors.length > 0 || allErrors.length === 0) && (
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

// 複製の直後の知らせ。日付の欄（定義ファイルの date・datetime）を空にしたので、新しい行事に合わせて入れてもらう。
// 入れ終わった欄は並べない（全部入れたら知らせも消える）。
function DuplicatedNotice({ definition, values }: { definition: Definition; values: Content }) {
  const dates = definition.sections.flatMap((s) => s.fields.filter((f) => f.type === "date" || f.type === "datetime").map((f) => ({ section: s, field: f })));
  const empty = dates.filter(({ section, field }) => matches(section.when, values) && (values[field.key] ?? "") === "");
  if (empty.length === 0) return null;
  return (
    <Callout tone="primary" role="status">
      <p className="font-medium">複製しました。日付は空にしました</p>
      <p className="text-sm">新しい行事に合わせて入れてください。日付が空のうちは、入力もれとして確定できません。場所・参加者・お金・行動予定の行は、元の書類のまま写しています。</p>
      <ul className="mt-1 flex flex-wrap gap-x-4 text-sm">
        {empty.map(({ section, field }) => (
          <li key={field.key}><a className="underline" href={`#${sectionAnchor(definition.sections.indexOf(section))}`}>{section.title}：{field.label}</a></li>
        ))}
      </ul>
    </Callout>
  );
}
