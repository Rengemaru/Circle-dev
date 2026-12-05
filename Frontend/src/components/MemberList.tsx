"use client";

import { useState, type ReactNode } from "react";
import { api } from "@/lib/api";
import { formMarkLabel, formatDate, personName, roleLabel } from "@/lib/format";
import type { FormMark, Member } from "@/lib/types";
import ConfirmButton from "./ConfirmButton";
import { Actions, Badge, DataList, Item, Note, type Column, type Tone } from "./ui";

const markTone: Record<FormMark, Tone> = { submitted: "success", listed: "info", not_yet: "warning", not_applicable: "neutral" };

// 部員（か退部した人）の一覧。チェックで選んで、入部届（か退部届）をまとめて「提出ずみ」にする。
// 押す前に、対象の人数と名前を確かめる。取り消しの操作はない。
//   form="entry"      … 在籍中の人の入部届（POST memberships/mark_submitted、form: entry）
//   form="withdrawal" … 退部した人の退部届（同じ口、form: withdrawal）
export default function MemberList({ circleId, members, form, extraAction, empty, onChanged }: { circleId: string; members: Member[]; form: "entry" | "withdrawal"; extraAction?: (m: Member) => ReactNode; empty: string; onChanged: () => void }) {
  const [selected, setSelected] = useState<string[]>([]);
  const formName = form === "entry" ? "入部届" : "退部届";
  const mark = (m: Member) => (form === "entry" ? m.entry_form : m.withdrawal_form);
  const selectable = (m: Member) => mark(m) !== "submitted";
  const targets = members.filter((m) => selected.includes(m.membership_id) && selectable(m));
  const toggle = (id: string) => setSelected((s) => (s.includes(id) ? s.filter((x) => x !== id) : [...s, id]));

  const submit = async () => {
    await api("POST", `/circles/${circleId}/memberships/mark_submitted`, { form, membership_ids: targets.map((m) => m.membership_id) });
    setSelected([]);
    onChanged();
  };

  const check = (m: Member) =>
    selectable(m) ? (
      <label className="-m-3 flex size-11 items-center justify-center md:m-0 md:size-auto md:justify-start">
        <input type="checkbox" checked={selected.includes(m.membership_id)} onChange={() => toggle(m.membership_id)} aria-label={`${personName(m.user.name)}を選ぶ`} className="size-[18px] accent-primary" />
      </label>
    ) : null;
  const markBadge = (m: Member, prefix = "") => <Badge tone={markTone[mark(m)]}>{prefix}{formMarkLabel[mark(m)]}</Badge>;
  const roles = (m: Member) => m.roles.map((r) => <Badge key={r} tone={r === "president" || r === "vice_president" ? "info" : "neutral"}>{roleLabel[r]}</Badge>);
  const meta = (m: Member) => (form === "entry" ? `${m.user.student_id ?? "—"} ・ ${formatDate(m.joined_at)} に入部` : `${m.user.student_id ?? "—"} ・ ${formatDate(m.withdrawn_at)} に退部`);

  const columns: Column<Member>[] = [
    { header: "", cell: check, width: "w-10" },
    { header: "氏名", cell: (m) => personName(m.user.name) },
    { header: "学生番号", cell: (m) => m.user.student_id ?? "—", width: "w-28" },
    ...(form === "entry"
      ? [{ header: "役", cell: (m: Member) => <Actions>{roles(m)}</Actions>, width: "w-28" }, { header: "入部した日", cell: (m: Member) => formatDate(m.joined_at), width: "w-32" }]
      : [{ header: "退部にした日", cell: (m: Member) => formatDate(m.withdrawn_at), width: "w-36" }]),
    { header: formName, cell: (m) => markBadge(m), width: "w-32" },
    ...(extraAction ? [{ header: "操作", cell: extraAction, width: "w-36" }] : []),
  ];

  return (
    <>
      {targets.length > 0 && (
        <div className="flex flex-col gap-2 rounded-lg bg-primary-soft px-4 py-2.5 md:flex-row md:items-center md:justify-between">
          <span className="font-medium">{targets.length} 人を選んでいます</span>
          <Actions>
            <ConfirmButton label={`${formName}を「提出ずみ」にする`} title={`${formName}を「提出ずみ」にしますか`} confirmLabel="提出ずみにする" onConfirm={submit}>
              <p className="font-medium">対象 {targets.length} 人</p>
              <ul>
                {targets.map((m) => (
                  <li key={m.membership_id}><span className="inline-block w-20 text-sub">{m.user.student_id}</span>{personName(m.user.name)}</li>
                ))}
              </ul>
              <Note>人数と名前を確かめてください。「提出ずみ」にすると、あとから取り消せません。</Note>
            </ConfirmButton>
            <button type="button" onClick={() => setSelected([])} className="flex min-h-11 items-center py-1 font-medium text-primary md:min-h-0">選ぶのをやめる</button>
          </Actions>
        </div>
      )}
      <DataList
        rows={members}
        rowKey={(m) => m.membership_id}
        empty={empty}
        columns={columns}
        card={(m) => <Item leading={check(m) && <span className="pt-0.5 pr-1">{check(m)}</span>} title={personName(m.user.name)} badges={<>{form === "entry" && roles(m)}{markBadge(m, `${formName}：`)}</>} meta={meta(m)} actions={extraAction?.(m)} />}
      />
    </>
  );
}
