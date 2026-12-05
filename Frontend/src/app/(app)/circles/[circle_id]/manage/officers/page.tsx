"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import { ErrorView, Loading } from "@/components/states";
import { Badge, Button, Callout, Card, Note, PageHeader, SelectField } from "@/components/ui";
import { api } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import { personName } from "@/lib/format";
import { useSession } from "@/lib/session";
import type { Me, Member, Officer, Paged, RoleKind } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 役の枠。部長1人、副部長2人まで、会計1人（開発者の決定）。API も同じ決まりで確かめる。
const SLOTS: { key: string; kind: RoleKind; label: string; admin: boolean }[] = [
  { key: "president", kind: "president", label: "部長", admin: true },
  { key: "vice1", kind: "vice_president", label: "副部長（1人目）", admin: true },
  { key: "vice2", kind: "vice_president", label: "副部長（2人目）", admin: true },
  { key: "treasurer", kind: "treasurer", label: "会計", admin: false },
];
type Chosen = Record<string, string>; // 枠 → 所属の ID（空は「いない」）

function initial(officers: Officer[]): Chosen {
  const vices = officers.filter((o) => o.kind === "vice_president").sort((a, b) => a.position - b.position);
  return {
    president: officers.find((o) => o.kind === "president")?.membership_id ?? "",
    vice1: vices[0]?.membership_id ?? "",
    vice2: vices[1]?.membership_id ?? "",
    treasurer: officers.find((o) => o.kind === "treasurer")?.membership_id ?? "",
  };
}

function OfficerForm({ officers, members, onSaved }: { officers: Officer[]; members: Member[]; onSaved: () => Promise<void> }) {
  const circle = useCircle();
  const before = initial(officers);
  const [chosen, setChosen] = useState<Chosen>(before);
  const name = (membershipId: string) => {
    const m = members.find((x) => x.membership_id === membershipId);
    return m ? `${personName(m.user.name)}（${m.user.student_id ?? "—"}）` : "いない";
  };
  const options = [{ value: "", label: "（いない）" }, ...members.map((m) => ({ value: m.membership_id, label: `${personName(m.user.name)}（${m.user.student_id ?? "—"}）` }))];
  const changes = SLOTS.filter((s) => before[s.key] !== chosen[s.key]);
  const others = officers.filter((o) => o.kind === "other");

  // 管理者（部長・副部長）かどうかが変わる人
  const admins = (c: Chosen) => new Set(SLOTS.filter((s) => s.admin && c[s.key]).map((s) => c[s.key]));
  const [was, will] = [admins(before), admins(chosen)];
  const lose = [...was].filter((id) => !will.has(id));
  const gain = [...will].filter((id) => !was.has(id));

  const save = async () => {
    const list = SLOTS.filter((s) => chosen[s.key]).map((s) => ({ membership_id: chosen[s.key], kind: s.kind }));
    await api("PUT", `/circles/${circle.id}/officers`, { officers: list });
    await onSaved();
  };

  return (
    <>
      <Card>
        <div className="grid gap-3 md:grid-cols-2 md:gap-4">
          {SLOTS.map((s) => (
            <div key={s.key} className="space-y-1">
              <SelectField label={`${s.label}（部員から選ぶ）`} value={chosen[s.key]} onChange={(v) => setChosen((c) => ({ ...c, [s.key]: v }))} options={options} />
              <Badge tone={s.admin ? "info" : "neutral"}>{s.admin ? "サークルの管理者になります" : "システムの権限は一般の部員と同じ"}</Badge>
            </div>
          ))}
        </div>
        {others.length > 0 && (
          <Callout>今の役員に「その他」の役の人がいます（{others.map((o) => personName(o.user.name)).join("、")}）。役は部長・副部長・会計だけになったので、変更すると外れます。</Callout>
        )}
      </Card>
      {changes.length > 0 && (
        <Card title="変わる所">
          {changes.map((s) => (
            <div key={s.key} className="space-y-0.5">
              <div className="rounded bg-danger-soft px-3 py-1.5 text-danger">− {s.label}：{name(before[s.key])}</div>
              <div className="rounded bg-success-soft px-3 py-1.5 text-success">＋ {s.label}：{name(chosen[s.key])}</div>
            </div>
          ))}
          {lose.map((id) => <p key={id}>{name(id)} は、サークルの管理者 → 一般の部員 になります。</p>)}
          {gain.map((id) => <p key={id}>{name(id)} は、一般の部員 → サークルの管理者 になります。</p>)}
        </Card>
      )}
      <div className="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
        <Note>部長と副部長が 1 人もいなくなる変更はできません。役員届は「新しく作る」から作れます。</Note>
        <div className="flex gap-2">
          <Button variant="secondary" full onClick={() => setChosen(before)} disabled={changes.length === 0}>元に戻す</Button>
          <ConfirmButton label="役員を変更する" full title="役員を変更しますか" confirmLabel="変更する" onConfirm={save} disabled={changes.length === 0}>
            {changes.map((s) => <p key={s.key}>{s.label}：{name(before[s.key])} → <span className="font-medium">{name(chosen[s.key])}</span></p>)}
            <Note>押すと、すぐに権限が切り替わります。変更は操作の記録に残ります。</Note>
          </ConfirmButton>
        </div>
      </div>
    </>
  );
}

export default function OfficersPage() {
  const circle = useCircle();
  const { reload: reloadMe } = useSession();
  const router = useRouter();
  const officers = useApi<{ officers: Officer[] }>(`/circles/${circle.id}/officers`);
  const members = useApi<{ members: Member[] } & Paged>(`/circles/${circle.id}/members?per=200`);
  const [savedAt, setSavedAt] = useState(0);

  const error = officers.error ?? members.error;
  if (error) return <ErrorView error={error} retry={() => { officers.reload(); members.reload(); }} />;
  if (!officers.data || !members.data) return <Loading />;

  // 変更のあと。自分が管理者でなくなったら、この画面はもう開けないのでホームへ。
  const onSaved = async () => {
    const me = await api<Me>("GET", "/me");
    reloadMe();
    const mine = me.circles.find((c) => c.id === circle.id);
    if (!me.user.super_admin && !mine?.admin) {
      router.replace(mine ? `/circles/${circle.id}` : "/");
      return;
    }
    setSavedAt(Date.now());
    officers.reload();
    members.reload();
  };

  return (
    <>
      <PageHeader title="役員の変更" sub={circle.name} />
      <Callout>「役員を変更する」を押すと、すぐに権限が切り替わります。役員届の確定は待ちません。変更は操作の記録に残ります。</Callout>
      {savedAt > 0 && <Callout tone="success" role="status">役員を変更しました。</Callout>}
      {/* 読み直すたびに、選んだ内容を今の役員に合わせ直す */}
      <OfficerForm key={officers.data.officers.map((o) => `${o.kind}:${o.membership_id}`).join(",")} officers={officers.data.officers} members={members.data.members} onSaved={onSaved} />
    </>
  );
}
