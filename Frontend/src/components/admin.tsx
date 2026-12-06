"use client";

// 全体の管理の画面で共通に使う部品。
import { useEffect, useState } from "react";
import { query } from "@/lib/api";
import { personName } from "@/lib/format";
import type { AdminUser, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";
import { TextField, buttonClass } from "./ui";

// 強い操作（止める・再開する、管理者の指定、停止・再開、電話番号の表示）で入れる「操作した人の名前」。
// 全体の管理者は執行部の共用アカウントなので、誰が操作したかを記録に残すために要る（空なら API が 422）。
export function OperatorNameField({ value, onChange, error }: { value: string; onChange: (value: string) => void; error?: string }) {
  return (
    <TextField
      label="操作した人の名前"
      value={value}
      onChange={onChange}
      error={error}
      autoComplete="off"
      hint="執行部の共用アカウントなので、誰が操作したかを操作の記録に残します。"
    />
  );
}

export function ReasonField({ label = "理由", value, onChange, error }: { label?: string; value: string; onChange: (value: string) => void; error?: string }) {
  return (
    <label className="block">
      <span className="mb-1.5 block text-xs text-sub">{label}</span>
      <textarea
        value={value}
        rows={2}
        aria-invalid={error ? true : undefined}
        onChange={(e) => onChange(e.target.value)}
        className={`w-full rounded-md border bg-surface px-3 py-2 text-sm ${error ? "border-danger" : "border-line"}`}
      />
      {error && <span role="alert" className="mt-1 block text-xs text-danger">{error}</span>}
    </label>
  );
}

// 打つたびに呼ばないよう、少し待ってから値を渡す。
export function useDebounced(value: string, delay = 300) {
  const [debounced, setDebounced] = useState(value);
  useEffect(() => {
    const timer = setTimeout(() => setDebounced(value.trim()), delay);
    return () => clearTimeout(timer);
  }, [value, delay]);
  return debounced;
}

export type PickedUser = { id: string; name: string | null; student_id: string | null };

// 利用者を1人選ぶ（管理者の指定で使う）。氏名か学生番号で探し、候補から選ぶ。
// 選べるのは、学生番号があり停止されていない人だけ（API の決まり。ほかの人は候補に出さない）。
export function UserPicker({ label, value, onChange, error }: { label: string; value: PickedUser | null; onChange: (user: PickedUser | null) => void; error?: string }) {
  const [editing, setEditing] = useState(false);
  const [q, setQ] = useState("");
  const search = useDebounced(q);
  const list = useApi<{ users: AdminUser[] } & Paged>(editing && search ? `/admin/users${query({ q: search, status: "active", per: 8 })}` : null, { keepPrevious: true });
  const candidates = (list.data?.users ?? []).filter((u) => u.student_id !== null);

  return (
    <div className="space-y-1.5">
      <span className="block text-xs text-sub">{label}</span>
      <div className={`flex flex-wrap items-center gap-x-3 gap-y-1 rounded-md border px-3 py-2 ${error ? "border-danger" : "border-line"}`}>
        <span className="flex-1">{value ? <>{personName(value.name)}<span className="ml-2 text-xs text-sub">{value.student_id}</span></> : <span className="text-sub">いません</span>}</span>
        <button type="button" className={buttonClass("link")} onClick={() => { setEditing(!editing); setQ(""); }}>{editing ? "閉じる" : value ? "変える" : "選ぶ"}</button>
        {value && <button type="button" className={buttonClass("link")} onClick={() => onChange(null)}>外す</button>}
      </div>
      {error && <span role="alert" className="block text-xs text-danger">{error}</span>}
      {editing && (
        <div className="space-y-1.5 rounded-md bg-bg p-2">
          <TextField label="氏名か学生番号で探す" value={q} onChange={setQ} inputMode="search" />
          {search && list.data && candidates.length === 0 && <p className="px-1 text-xs text-sub">合う人がいません（学生番号のない人と停止中の人は選べません）。</p>}
          <ul className="space-y-1">
            {candidates.map((u) => (
              <li key={u.id}>
                <button
                  type="button"
                  className="flex min-h-11 w-full flex-col justify-center rounded-md border border-line bg-surface px-3 py-1.5 text-left md:min-h-0"
                  onClick={() => { onChange({ id: u.id, name: u.name, student_id: u.student_id }); setEditing(false); }}
                >
                  <span className="font-medium">{personName(u.name)}<span className="ml-2 text-xs font-normal text-sub">{u.student_id}</span></span>
                  {u.circles.length > 0 && <span className="text-xs text-sub">{u.circles.map((c) => c.name).join("、")}</span>}
                </button>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}
