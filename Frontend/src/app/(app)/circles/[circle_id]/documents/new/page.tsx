import { Badge, Button, MockNote, PageHeader } from "@/components/ui";
import { getDocumentKinds } from "@/lib/mock";

// 新しく作る。まだモック（データは src/mock の JSON）。「作る」は決まった書類の入力画面へ進むだけ。
export default function NewDocumentPage() {
  return (
    <>
      <MockNote />
      <PageHeader title="新しく作る" sub="作る書類の種類を選びます。作れない種類は表示されません。" />
      <div className="grid gap-3 md:grid-cols-3 md:gap-5">
        {getDocumentKinds().map((k) => (
          <section key={k.key} className="flex flex-col gap-2 rounded-[10px] border border-line bg-surface p-4 md:gap-3 md:px-6 md:py-5">
            <span><Badge tone={k.adminOnly ? "info" : "neutral"}>{k.adminOnly ? "部長・副部長だけ" : "だれでも作れる"}</Badge></span>
            <h2 className="text-[15px] font-bold md:text-lg">{k.name}</h2>
            <p className="flex-1 text-xs text-sub md:text-sm">{k.description}</p>
            <span><Button variant="secondary" href="/documents/d7/edit">作る</Button></span>
          </section>
        ))}
      </div>
    </>
  );
}
