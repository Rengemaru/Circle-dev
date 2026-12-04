import { Button, Field, KeepAfterGraduation, Note } from "@/components/ui";
import { getMe } from "@/lib/mock";

export default function RegisterPage() {
  const me = getMe();
  return (
    <main className="flex min-h-screen items-center justify-center p-4 md:py-12">
      <div className="w-full max-w-[600px] space-y-5 rounded-xl border border-line bg-surface p-5 md:px-10 md:py-9">
        <div>
          <h1 className="text-lg font-bold md:text-2xl">はじめに登録します</h1>
          <p className="mt-2 text-sub">ここで入れた内容は、書類の責任者欄や名簿に自動で入ります。</p>
        </div>
        <div className="grid gap-4 md:grid-cols-2">
          <Field label="学生番号（7桁）" value={me.studentId} />
          <Field label="氏名" value={me.name} />
        </div>
        <div className="rounded-md bg-bg px-3 py-2.5">
          <span className="mr-2 text-xs text-sub">学科（学生番号から自動で入ります）</span>
          {me.faculty} {me.department}
        </div>
        <div className="grid gap-4 md:grid-cols-2">
          <Field label="電話番号" value={me.phone} />
          <Field label="卒業予定の年度" value={`${me.graduationYear} 年度`} />
        </div>
        <KeepAfterGraduation value={me.keepAfterGraduation} />
        <Note>アカウントは、卒業予定の年度が終わって1か月後に消えます。あとからプロフィールで変えられます。</Note>
        <div className="flex justify-end"><Button href="/join">登録する</Button></div>
      </div>
    </main>
  );
}
