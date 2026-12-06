"use client";

// 全体の管理：サークル（GET・POST /admin/circles、PATCH /admin/circles/:id、PUT /admin/circles/:id/officers）。
// 一番上に、全体の管理者の「やること」（GET /admin/home。管理者がいないサークル）を出す。
// 止める・再開する・管理者の指定は強い操作なので、操作した人の名前を入れる（空なら API が 422 を返し、欄の下に理由を出す）。
import { useEffect, useState } from "react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import { OperatorNameField, UserPicker, useDebounced, type PickedUser } from "@/components/admin";
import { ErrorView, Loading } from "@/components/states";
import { Actions, Badge, Callout, DataList, Item, Note, PageHeader, SelectField, TextField } from "@/components/ui";
import { api, fieldErrors, query, type ApiError } from "@/lib/api";
import { personName, roleLabel } from "@/lib/format";
import type { AdminCircle, HomeTodo, Officer, Paged, RoleKind } from "@/lib/types";
import { useApi } from "@/lib/useApi";

const PER = 100;
const none = <span className="text-xs text-sub">いません</span>;

const statusBadge = (c: AdminCircle) =>
  c.status === "inactive" ? <Badge>止まっています</Badge> : !c.has_admin ? <Badge tone="danger">管理者がいません</Badge> : <Badge tone="success">活動中</Badge>;
const adminsOf = (c: AdminCircle, kind: RoleKind) => c.admins.filter((a) => a.kind === kind).map((a) => personName(a.user.name)).join("、");

export default function AdminCirclesPage() {
  const search = useSearchParams();
  const router = useRouter();
  const pathname = usePathname();
  const status = search.get("status") ?? "all";
  const [q, setQ] = useState(search.get("q") ?? "");
  const debounced = useDebounced(q);
  // 絞り込みは URL の ? に入れる（戻るボタンで消えないように）。
  useEffect(() => {
    if (debounced !== (search.get("q") ?? "")) router.replace(pathname + query({ q: debounced, status: status === "all" ? "" : status }), { scroll: false });
  }, [debounced, search, status, pathname, router]);

  const list = useApi<{ circles: AdminCircle[] } & Paged>(`/admin/circles${query({ q: search.get("q"), status, per: PER })}`, { keepPrevious: true });
  const home = useApi<{ todos: HomeTodo[] }>("/admin/home");
  const reload = () => { list.reload(); home.reload(); };

  const noAdmin = home.data?.todos.find((t) => t.type === "circles_without_admin");
  const filtered = !!search.get("q") || status !== "all";

  const actions = (c: AdminCircle) => (
    <Actions>
      <OfficersButton circle={c} onDone={reload} />
      <StatusButton circle={c} onDone={reload} />
    </Actions>
  );

  return (
    <>
      <PageHeader title="サークル" sub={list.data ? `全体の管理 ・ ${list.data.total} 団体` : "全体の管理"}>
        <CreateCircleButton onDone={reload} />
      </PageHeader>

      {noAdmin && noAdmin.type === "circles_without_admin" && (
        <Callout tone="warning">
          <p className="font-medium">やること：管理者（部長・副部長）がいないサークルが {noAdmin.count} つあります</p>
          <p className="mt-1">{noAdmin.circles.map((c) => `${c.name}${c.status === "inactive" ? "（止まっています）" : ""}`).join("、")}</p>
          <p className="mt-1 text-xs text-sub">下の一覧の「管理者を指定」から決めます。止まっているサークルにも指定できます。</p>
        </Callout>
      )}
      {home.data && !noAdmin && <Note>やること：今やることはありません（管理者がいないサークルはありません）。</Note>}

      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <TextField label="団体名で探す" value={q} onChange={setQ} inputMode="search" className="md:w-[280px]" />
        <SelectField
          label="状態"
          value={status}
          onChange={(v) => router.replace(pathname + query({ q: search.get("q"), status: v === "all" ? "" : v }), { scroll: false })}
          options={[{ value: "all", label: "すべて" }, { value: "active", label: "活動中" }, { value: "inactive", label: "止まっている" }]}
          className="md:w-[180px]"
        />
      </div>

      {list.error ? (
        <ErrorView error={list.error} retry={list.reload} />
      ) : !list.data ? (
        <Loading />
      ) : (
        <>
          <DataList
            rows={list.data.circles}
            rowKey={(c) => c.id}
            empty={filtered ? "この絞り込みに合うサークルはありません。" : "サークルはまだありません。「サークルを作る」から作ります。"}
            columns={[
              { header: "団体名", cell: (c) => <>{c.name}{c.room_number && <span className="ml-2 text-xs text-sub">部室 {c.room_number}</span>}</> },
              { header: "部員", cell: (c) => `${c.member_count} 人`, width: "w-20" },
              { header: "部長", cell: (c) => adminsOf(c, "president") || none, width: "w-36" },
              { header: "副部長", cell: (c) => adminsOf(c, "vice_president") || none, width: "w-40" },
              { header: "状態", cell: statusBadge, width: "w-36" },
              { header: "操作", cell: actions, width: "w-48" },
            ]}
            card={(c) => (
              <Item
                title={c.name}
                badges={statusBadge(c)}
                meta={c.has_admin ? `${c.member_count} 人 ・ 部長 ${adminsOf(c, "president") || "いません"} ・ 副部長 ${adminsOf(c, "vice_president") || "いません"}` : `${c.member_count} 人 ・ 部長と副部長がいません`}
                actions={actions(c)}
              />
            )}
          />
          {list.data.total > list.data.circles.length && <Note>{list.data.total} 団体のうち、先頭の {list.data.circles.length} 団体を出しています。名前で探してください。</Note>}
        </>
      )}
      <Note>部長と副部長が退部や卒業でいなくなったサークルは、「管理者がいません」と表示されます。</Note>
    </>
  );
}

// サークルを作る。作ったばかりのサークルには部員も管理者もいないので、続けて「管理者を指定」する。
function CreateCircleButton({ onDone }: { onDone: () => void }) {
  const [form, setForm] = useState({ name: "", short_name: "", room_number: "" });
  const set = (key: keyof typeof form) => (value: string) => setForm((f) => ({ ...f, [key]: value }));
  return (
    <ConfirmButton
      label="サークルを作る"
      title="サークルを作る"
      confirmLabel="作る"
      onOpen={() => setForm({ name: "", short_name: "", room_number: "" })}
      errorFields={["name", "short_name", "room_number"]}
      onConfirm={async () => {
        await api("POST", "/admin/circles", form);
        onDone();
      }}
    >
      {(error: ApiError | null) => {
        const errors = fieldErrors(error);
        return (
          <>
            <TextField label="団体名" value={form.name} onChange={set("name")} error={errors.name} />
            <div className="grid grid-cols-2 gap-2">
              <TextField label="略称（なくてもよい）" value={form.short_name} onChange={set("short_name")} error={errors.short_name} />
              <TextField label="部室番号（なくてもよい）" value={form.room_number} onChange={set("room_number")} error={errors.room_number} />
            </div>
            <Note>作ったばかりのサークルには部員も管理者もいません。作ったあとで「管理者を指定」から部長・副部長を決めます。</Note>
          </>
        );
      }}
    </ConfirmButton>
  );
}

// 止める・再開する。止める前の確認に、読むだけになる内容を出す（画面の一覧と流れ §8-1）。
function StatusButton({ circle, onDone }: { circle: AdminCircle; onDone: () => void }) {
  const [operator, setOperator] = useState("");
  const stopping = circle.status === "active";
  return (
    <ConfirmButton
      label={stopping ? "止める" : "再開する"}
      variant="link"
      title={stopping ? `${circle.name}を止めますか` : `${circle.name}を再開しますか`}
      confirmLabel={stopping ? "止める" : "再開する"}
      confirmVariant={stopping ? "danger" : "primary"}
      onOpen={() => setOperator("")}
      errorFields={["operator_name"]}
      onConfirm={async () => {
        await api("PATCH", `/admin/circles/${circle.id}`, { status: stopping ? "inactive" : "active", operator_name: operator });
        onDone();
      }}
    >
      {(error: ApiError | null) => (
        <>
          {stopping ? (
            <>
              <p>止まっている間は、このサークルは読むだけになります。</p>
              <ul className="list-disc space-y-0.5 pl-5">
                <li>できること：書類を見る、PDF を出す</li>
                <li>できないこと：書類を作る・直す・確定する、入部申請、受理、部員と役員の変更、サークルの設定（全体の管理者も同じ）</li>
              </ul>
              <Note>再開できるのは全体の管理者です。止めている間も「管理者を指定」はできます。</Note>
            </>
          ) : (
            <p>再開すると、このサークルの部員はまた書類を作ったり直したりできるようになります。</p>
          )}
          <OperatorNameField value={operator} onChange={setOperator} error={fieldErrors(error).operator_name} />
        </>
      )}
    </ConfirmButton>
  );
}

type Slot = "president" | "vice1" | "vice2";
const slotKind: Record<Slot, RoleKind> = { president: "president", vice1: "vice_president", vice2: "vice_president" };

// 管理者（部長・副部長）を指定する。API は役員の並びをまとめて入れ替えるので、
// 今の役員（GET /circles/:circle_id/officers）を読み、会計はそのまま残して送る。
// まだ部員でない人を選ぶと、同時に部員になる（入部申請は要らない。入部届の印は「まだ」）。
function OfficersButton({ circle, onDone }: { circle: AdminCircle; onDone: () => void }) {
  const [opened, setOpened] = useState(false);
  const officers = useApi<{ officers: Officer[] }>(opened ? `/circles/${circle.id}/officers` : null);
  // 選び直した値。null なら今の役員のまま（開くたびに null に戻す）。
  const [edited, setEdited] = useState<Record<Slot, PickedUser | null> | null>(null);
  const [operator, setOperator] = useState("");

  const current = officers.data?.officers;
  const pick = (kind: RoleKind, index: number) => {
    const o = (current ?? []).filter((x) => x.kind === kind)[index];
    return o ? { id: o.user.id, name: o.user.name, student_id: o.user.student_id } : null;
  };
  const slots = edited ?? { president: pick("president", 0), vice1: pick("vice_president", 0), vice2: pick("vice_president", 1) };
  const setSlot = (slot: Slot) => (user: PickedUser | null) => setEdited({ ...slots, [slot]: user });

  const kept = (current ?? []).filter((o) => o.kind !== "president" && o.kind !== "vice_president");
  const order = (Object.keys(slotKind) as Slot[]).filter((s) => slots[s]);
  const entries = [...order.map((s) => ({ user_id: slots[s]!.id, kind: slotKind[s] })), ...kept.map((o) => ({ user_id: o.user.id, kind: o.kind }))];
  const slotError = (error: ApiError | null, slot: Slot) => {
    const index = order.indexOf(slot);
    return index < 0 ? undefined : fieldErrors(error)[`officers[${index}].user_id`];
  };
  const mappedFields = ["operator_name", ...order.map((_, i) => `officers[${i}].user_id`)];

  return (
    <ConfirmButton
      label="管理者を指定"
      variant="link"
      title={`${circle.name}の管理者を指定する`}
      confirmLabel="指定する"
      onOpen={() => { setOperator(""); setEdited(null); if (opened) officers.reload(); else setOpened(true); }}
      errorFields={mappedFields}
      onConfirm={async () => {
        await api("PUT", `/admin/circles/${circle.id}/officers`, { officers: entries, operator_name: operator });
        onDone();
      }}
    >
      {(error: ApiError | null) =>
        officers.error ? (
          <ErrorView error={officers.error} retry={officers.reload} />
        ) : !current ? (
          <Loading />
        ) : (
          <>
            <p>指定した時点で、その人がこのサークルの部長・副部長になります。部長・副部長のどちらかは1人以上要ります。</p>
            <UserPicker label="部長" value={slots.president} onChange={setSlot("president")} error={slotError(error, "president")} />
            <UserPicker label="副部長" value={slots.vice1} onChange={setSlot("vice1")} error={slotError(error, "vice1")} />
            <UserPicker label="副部長（2人目・いなくてもよい）" value={slots.vice2} onChange={setSlot("vice2")} error={slotError(error, "vice2")} />
            {kept.length > 0 && <Note>そのまま残す役員：{kept.map((o) => `${roleLabel[o.kind]} ${personName(o.user.name)}`).join("、")}</Note>}
            <Note>まだ部員でない人を選ぶと、同時に部員になります（入部申請は要りません。入部届の印は「まだ」になります）。</Note>
            <OperatorNameField value={operator} onChange={setOperator} error={fieldErrors(error).operator_name} />
          </>
        )
      }
    </ConfirmButton>
  );
}
