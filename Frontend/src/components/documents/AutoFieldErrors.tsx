"use client";

// 自動で入る欄が様式の枠に入らなかったとき（422 の details に auto: true）の知らせ。入力と確認の画面で出す（TASK_23）。
// 部員が書類の画面では直せないので、欄ごとに理由と「どこで・誰が直すか」（src/lib/autoFix.ts）を出す。
import { detailMessage, type ApiErrorDetail } from "@/lib/api";
import { autoDetails, autoFix } from "@/lib/autoFix";
import { Button } from "../ui";

export default function AutoFieldErrors({ details }: { details: ApiErrorDetail[] | undefined }) {
  const autos = autoDetails(details);
  if (autos.length === 0) return null;
  return (
    <div role="alert" className="rounded-lg bg-danger-soft px-4 py-3 text-danger">
      <p className="font-medium">この欄は自動で入ります。自分では直せません</p>
      <ul className="mt-1 space-y-1.5 text-sm">
        {autos.map((d, i) => {
          const fix = autoFix(d);
          return (
            <li key={`${d.field}-${d.row ?? ""}-${d.column ?? ""}-${i}`}>
              <span className="font-medium">{fix.what}</span>：{detailMessage(d)}
              <span className="block text-ink">直し方：{fix.how}</span>
              {fix.profile && <Button variant="link" href="/profile">プロフィールを直す</Button>}
            </li>
          );
        })}
      </ul>
      <p className="mt-1.5 text-xs text-sub">直してもらった後に、もう一度保存か確定をすると、新しい値が入ります。</p>
    </div>
  );
}
