import { Badge, Button, Card, DataList, Field, Item, Note, PageHeader } from "@/components/ui";
import { getCircles, getMe, getMyJoinRequests } from "@/lib/mock";

// 却下の理由はシステムに持たない。聞き先だけを出す。
const askDirectly = "理由は部長・副部長に直接聞いてください";

export default function JoinPage() {
  const requests = getMyJoinRequests();
  const circles = getCircles().filter((c) => c.status !== "stopped");
  const status = (id: string) => requests.find((r) => r.circleId === id);
  const state = (id: string) => {
    const r = status(id);
    if (!r) return null;
    return r.status === "pending" ? <Badge tone="info">申請中</Badge> : <Badge tone="danger">却下されました</Badge>;
  };
  const rejectedNote = (id: string) => (status(id)?.status === "rejected" ? <div className="text-xs font-normal text-sub">{askDirectly}</div> : null);
  const action = (id: string) => {
    const r = status(id);
    if (!r) return <Button href="/">申請する</Button>;
    return r.status === "pending" ? <span className="text-xs text-sub">返事を待っています</span> : <Button variant="secondary">もう一度申請</Button>;
  };
  return (
    <div className="min-h-screen">
      <header className="flex items-center justify-between border-b border-line bg-surface px-4 py-3.5 md:px-10">
        <span className="text-[15px] font-bold">サークル書類</span>
        <span className="text-xs text-sub">{getMe().name}</span>
      </header>
      <main className="mx-auto max-w-[1200px] space-y-4 px-4 py-5 md:space-y-6 md:px-10 md:py-8">
        <PageHeader title="サークルに入部申請する" sub="部長か副部長が受理すると、そのサークルの書類を作れるようになります。" />
        <div className="grid gap-4 md:grid-cols-[1fr_380px] md:gap-6">
          <div className="space-y-4 md:order-1">
            <Field label="サークルを探す" value="" className="md:max-w-[360px]" />
            <DataList
              rows={circles}
              rowKey={(c) => c.id}
              columns={[
                { header: "団体名", cell: (c) => <>{c.name}{rejectedNote(c.id)}</> },
                { header: "状態", cell: (c) => state(c.id), width: "w-40" },
                { header: "", cell: (c) => action(c.id), width: "w-40" },
              ]}
              card={(c) => <Item title={c.name} badges={state(c.id)} body={rejectedNote(c.id)} actions={action(c.id)} />}
            />
          </div>
          <Card title="申請の状態" className="self-start md:order-2 order-first">
            {requests.map((r) => (
              <div key={r.circleId} className="flex items-center justify-between">
                <div>
                  <div className="font-medium">{r.circle}</div>
                  <div className="text-xs text-sub">{r.date} に{r.status === "pending" ? "申請" : `却下（${r.count}回目）`}</div>
                  {r.status === "rejected" && <div className="text-xs text-sub">{askDirectly}</div>}
                </div>
                <Badge tone={r.status === "pending" ? "info" : "danger"}>{r.status === "pending" ? "申請中" : "却下"}</Badge>
              </div>
            ))}
            <Note>まだどのサークルにも入っていません。受理されるまで書類は作れません。</Note>
          </Card>
        </div>
      </main>
    </div>
  );
}
