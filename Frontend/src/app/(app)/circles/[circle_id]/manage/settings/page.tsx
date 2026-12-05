"use client";

import { useState } from "react";
import ConfirmButton from "@/components/ConfirmButton";
import { ErrorView, FormError, Loading } from "@/components/states";
import { Actions, Button, Callout, Card, DataList, Item, Note, PageHeader, TextField } from "@/components/ui";
import { api, asApiError, fieldErrors, type ApiError } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import type { Advisor, Circle } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 部室番号を直す（PATCH /circles/:circle_id）。団体名は全体の管理者だけが変えられる。
function BasicForm({ circle, onSaved }: { circle: Circle; onSaved: () => void }) {
  const [room, setRoom] = useState(circle.room_number ?? "");
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  const save = async () => {
    setBusy(true);
    setSaved(false);
    setError(null);
    try {
      await api("PATCH", `/circles/${circle.id}`, { room_number: room });
      setSaved(true);
      onSaved();
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <form className="space-y-3" onSubmit={(e) => { e.preventDefault(); save(); }}>
      <div className="grid gap-3 md:grid-cols-[1fr_200px] md:gap-4">
        <TextField label="団体名（変えられません）" value={circle.name} readOnly />
        <TextField label="部室番号" value={room} onChange={setRoom} error={fieldErrors(error).room_number} />
      </div>
      <Note>団体名の変更は執行部に連絡してください。部室番号は、クラブハウス使用申請書と部室借用誓約書に入ります。</Note>
      <FormError error={error} fields={["room_number"]} />
      {saved && <Callout tone="success" role="status">保存しました。</Callout>}
      <div className="flex justify-end"><Button type="submit" disabled={busy}>{busy ? "送っています…" : "保存する"}</Button></div>
    </form>
  );
}

const ADVISOR_FIELDS = ["name", "title", "phone"];

// 顧問を足す・直すときの小さな入力の画面。
function AdvisorDialog({ label, variant, title, advisor, onSubmit }: { label: string; variant: "secondary" | "link"; title: string; advisor?: Advisor; onSubmit: (body: { name: string; title: string; phone: string }) => Promise<void> }) {
  const [name, setName] = useState("");
  const [job, setJob] = useState("");
  const [phone, setPhone] = useState("");
  const reset = () => {
    setName(advisor?.name ?? "");
    setJob(advisor?.title ?? "");
    setPhone(advisor?.phone ?? "");
  };
  return (
    <ConfirmButton label={label} variant={variant} title={title} confirmLabel={advisor ? "保存する" : "足す"} onOpen={reset} onConfirm={() => onSubmit({ name, title: job, phone })} errorFields={ADVISOR_FIELDS}>
      {(error) => {
        const errors = fieldErrors(error);
        return (
          <>
            <TextField label="氏名" value={name} onChange={setName} error={errors.name} />
            <TextField label="職名（教授、准教授 など）" value={job} onChange={setJob} error={errors.title} />
            <TextField label="電話番号" value={phone} onChange={setPhone} error={errors.phone} type="tel" inputMode="tel" />
            <Note>顧問の電話番号は、部長・副部長と全体の管理者にだけ見えます。</Note>
          </>
        );
      }}
    </ConfirmButton>
  );
}

export default function CircleSettingsPage() {
  const circle = useCircle();
  const advisors = useApi<{ advisors: Advisor[] }>(`/circles/${circle.id}/advisors`);
  if (advisors.error) return <ErrorView error={advisors.error} retry={advisors.reload} />;
  if (!advisors.data || !circle.circle) return <Loading />;

  const edit = (a: Advisor) => (
    <Actions>
      <AdvisorDialog label="直す" variant="link" title="顧問を直す" advisor={a} onSubmit={async (body) => { await api("PATCH", `/advisors/${a.id}`, body); advisors.reload(); }} />
      <ConfirmButton label="外す" variant="link" title="顧問を外しますか" confirmLabel="外す" confirmVariant="danger" onConfirm={async () => { await api("DELETE", `/advisors/${a.id}`); advisors.reload(); }}>
        <p className="font-medium">{a.name}{a.title ? `（${a.title}）` : ""}</p>
        <Note>外すと、これから作る書類の顧問欄と、引率者の選択肢に出なくなります。</Note>
      </ConfirmButton>
    </Actions>
  );

  return (
    <>
      <PageHeader title="サークルの設定" sub={circle.name} />
      <div className="max-w-[820px] space-y-4">
        <Card title="基本">
          <BasicForm key={circle.circle.room_number ?? ""} circle={circle.circle} onSaved={circle.reload} />
        </Card>
        <Card title="顧問" action={<AdvisorDialog label="顧問を足す" variant="secondary" title="顧問を足す" onSubmit={async (body) => { await api("POST", `/circles/${circle.id}/advisors`, body); advisors.reload(); }} />}>
          <Note>顧問はログインしません。書類の顧問欄と、引率者の選択肢に使います。</Note>
          <DataList
            rows={advisors.data.advisors}
            rowKey={(a) => a.id}
            empty="顧問はまだ登録されていません。"
            columns={[
              { header: "氏名", cell: (a) => a.name },
              { header: "職名", cell: (a) => a.title || "—", width: "w-36" },
              { header: "電話番号", cell: (a) => a.phone || "—", width: "w-40" },
              { header: "操作", cell: edit, width: "w-32" },
            ]}
            card={(a) => <Item title={a.name} meta={`${a.title || "—"} ・ ${a.phone || "—"}`} actions={edit(a)} />}
          />
        </Card>
      </div>
    </>
  );
}
