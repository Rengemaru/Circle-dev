"use client";

import { useState } from "react";
import { api, asApiError, fieldErrors, type ApiError } from "@/lib/api";
import type { Department, Me } from "@/lib/types";
import { useApi } from "@/lib/useApi";
import { FormError } from "./states";
import { AutoValue, Button, Callout, KeepAfterGraduation, Note, PhoneNote, TextField } from "./ui";

const FIELDS = ["name", "phone", "graduation_year", "keep_after_graduation"];

// 学生番号の最初の2桁から学部・学科を引く。対応表にない番号は 404 が返る。
function DepartmentValue({ studentId }: { studentId: string }) {
  const { data, error } = useApi<{ department: Department }>(`/departments/${studentId.slice(0, 2)}`);
  if (data) return <>{data.department.faculty} {data.department.department}</>;
  if (error) return <span className="text-sub">{error.status === 404 ? "対応表にまだありません" : "読めませんでした"}</span>;
  return <span className="text-sub">…</span>;
}

// 初回登録（POST /me）とプロフィールを直す（PATCH /me）の入力欄。項目と入力の決まりは同じ。
// 学生番号のない人（教職員など）は、氏名だけ。
export default function ProfileForm({ me, mode, onSaved }: { me: Me; mode: "register" | "profile"; onSaved: (me: Me) => void }) {
  const user = me.user;
  const student = user.student_id !== null;
  const [name, setName] = useState(user.name ?? "");
  const [phone, setPhone] = useState(user.phone ?? "");
  const [year, setYear] = useState(user.graduation_year?.toString() ?? "");
  const [keep, setKeep] = useState<boolean | null>(user.keep_after_graduation);
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const errors = fieldErrors(error);

  const submit = async () => {
    setBusy(true);
    setSaved(false);
    setError(null);
    try {
      const body = student ? { name, phone: phone || null, graduation_year: year === "" ? null : Number(year), keep_after_graduation: keep } : { name };
      const result = await api<Me>(mode === "register" ? "POST" : "PATCH", "/me", body);
      setSaved(true);
      onSaved(result);
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); submit(); }}>
      {student ? (
        <div className="grid gap-3 md:grid-cols-2 md:gap-4">
          <AutoValue label="学生番号（メールアドレスから自動で入ります）">{user.student_id}</AutoValue>
          <AutoValue label="学科（学生番号から自動で入ります）"><DepartmentValue studentId={user.student_id!} /></AutoValue>
        </div>
      ) : (
        <Callout tone="primary">学生番号のないアカウント（教職員など）です。登録するのは氏名だけです。入部申請はできません。</Callout>
      )}
      <TextField label="氏名" value={name} onChange={setName} error={errors.name} autoComplete="name" />
      {student && (
        <>
          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            <TextField label="電話番号" value={phone} onChange={setPhone} error={errors.phone} type="tel" inputMode="tel" autoComplete="tel" />
            <TextField label="卒業予定の年度（西暦）" value={year} onChange={(v) => setYear(v.replace(/[^0-9]/g, ""))} error={errors.graduation_year} inputMode="numeric" placeholder="2028" />
          </div>
          <PhoneNote />
          <KeepAfterGraduation value={keep} onChange={setKeep} error={errors.keep_after_graduation} />
          {mode === "register" && <Note>アカウントは、卒業予定の年度が終わって1か月後に消えます。あとからプロフィールで変えられます。</Note>}
        </>
      )}
      <FormError error={error} fields={FIELDS} />
      {saved && mode === "profile" && <Callout tone="success" role="status">保存しました。</Callout>}
      <div className="flex justify-end">
        <Button type="submit" disabled={busy}>{busy ? "送っています…" : mode === "register" ? "登録する" : "保存する"}</Button>
      </div>
    </form>
  );
}
