"use client";

// 全体の設定（GET・PATCH /admin/settings）。今の設定は保存期限の年数だけ（画面の一覧と流れ §8）。
import { useState } from "react";
import { ErrorView, FormError, Loading } from "@/components/states";
import { Button, Callout, Card, Note, PageHeader, TextField } from "@/components/ui";
import { api, asApiError, fieldErrors, type ApiError } from "@/lib/api";
import { useApi } from "@/lib/useApi";

type Settings = { retention_years: number };

export default function AdminSettingsPage() {
  const settings = useApi<{ settings: Settings }>("/admin/settings");
  const [draft, setDraft] = useState<string | null>(null); // 打ち直した値。null なら今の設定のまま
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const [saved, setSaved] = useState<number | null>(null); // 保存した年数（保存しましたの表示）

  const current = settings.data?.settings.retention_years;
  const years = draft ?? (current === undefined ? "" : String(current));

  const save = async () => {
    setBusy(true);
    setError(null);
    setSaved(null);
    try {
      const result = await api<{ settings: Settings }>("PATCH", "/admin/settings", { retention_years: years.trim() });
      setSaved(result.settings.retention_years);
      setDraft(String(result.settings.retention_years));
      settings.reload();
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(false);
    }
  };

  if (settings.error) return <ErrorView error={settings.error} retry={settings.reload} />;
  return (
    <>
      <PageHeader title="全体の設定" sub="全体の管理" />
      {!settings.data ? (
        <Loading />
      ) : (
        <div className="max-w-[720px] space-y-4">
          <Card title="過去の記録の保存期限">
            <TextField
              label="年数（年）"
              value={years}
              onChange={(v) => { setDraft(v); setSaved(null); }}
              inputMode="numeric"
              error={fieldErrors(error).retention_years}
              hint="1〜100 の整数"
              className="max-w-[160px]"
            />
            <Note>最後の更新からこの年数がたった書類・行事・操作の記録は、自動で消えます。PDF は保存せず、出すたびに作ります。</Note>
            <FormError error={error} fields={["retention_years"]} />
            {saved !== null && <Callout tone="success" role="status">保存しました（{saved} 年）。</Callout>}
            <div className="flex justify-end">
              <Button onClick={save} disabled={busy || years.trim() === String(current)}>{busy ? "保存しています…" : "保存する"}</Button>
            </div>
          </Card>
        </div>
      )}
    </>
  );
}
