"use client";

import { useState } from "react";
import { Actions, Badge, Button, DataList, Item, type Tone } from "./ui";
import type { Member } from "@/lib/mock";

const entry: Record<string, { label: string; tone: Tone }> = {
  submitted: { label: "提出ずみ", tone: "success" },
  listed: { label: "届に載せた", tone: "info" },
  none: { label: "まだ", tone: "warning" },
};

// 部員の一覧。チェックで選んで、入部届をまとめて「提出ずみ」にする。
export default function MemberList({ members }: { members: Member[] }) {
  const [selected, setSelected] = useState<string[]>(members.filter((m) => m.entryForm !== "submitted").slice(0, 2).map((m) => m.id));
  const toggle = (id: string) => setSelected((s) => (s.includes(id) ? s.filter((x) => x !== id) : [...s, id]));
  const check = (m: Member) => <input type="checkbox" checked={selected.includes(m.id)} onChange={() => toggle(m.id)} aria-label={`${m.name}を選ぶ`} className="size-[18px] accent-primary" />;
  const entryBadge = (m: Member, prefix = "") => <Badge tone={entry[m.entryForm].tone}>{prefix}{entry[m.entryForm].label}</Badge>;
  const role = (m: Member) => (m.role === "部長" || m.role === "副部長" ? <Badge tone="info">{m.role}</Badge> : m.role);
  const withdraw = (m: Member) => (m.role === "部長" ? null : <Button variant="link">退部にする</Button>);
  return (
    <>
      {selected.length > 0 && (
        <div className="flex flex-col gap-2 rounded-lg bg-primary-soft px-4 py-2.5 md:flex-row md:items-center md:justify-between">
          <span className="font-medium">{selected.length} 人を選んでいます</span>
          <Actions>
            <Button>入部届を「提出ずみ」にする</Button>
            <button type="button" onClick={() => setSelected([])} className="py-1 font-medium text-primary">選ぶのをやめる</button>
          </Actions>
        </div>
      )}
      <DataList
        rows={members}
        rowKey={(m) => m.id}
        columns={[
          { header: "", cell: check, width: "w-10" },
          { header: "氏名", cell: (m) => m.name },
          { header: "学生番号", cell: (m) => m.studentId, width: "w-28" },
          { header: "学科", cell: (m) => m.department, width: "w-40" },
          { header: "役", cell: role, width: "w-24" },
          { header: "入部届", cell: (m) => entryBadge(m), width: "w-32" },
          { header: "操作", cell: withdraw, width: "w-28" },
        ]}
        card={(m) => <Item leading={<span className="pt-0.5">{check(m)}</span>} title={m.name} badges={<>{m.role && <Badge tone="info">{m.role}</Badge>}{entryBadge(m, "入部届：")}</>} meta={`${m.studentId} ・ ${m.department}`} actions={withdraw(m)} />}
      />
    </>
  );
}
