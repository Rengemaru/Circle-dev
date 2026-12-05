import { AutoValue, Button, Field, KeepAfterGraduation, Note, PhoneNote } from "@/components/ui";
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
        <div className="grid gap-3 md:grid-cols-2 md:gap-4">
          <AutoValue label="学生番号（メールアドレスから自動で入ります）">{me.studentId}</AutoValue>
          <AutoValue label="学科（学生番号から自動で入ります）">{me.faculty} {me.department}</AutoValue>
        </div>
        <Field label="氏名" value={me.name} />
        <div className="grid gap-4 md:grid-cols-2">
          <Field label="電話番号" value={me.phone} />
          <Field label="卒業予定の年度" value={`${me.graduationYear} 年度`} />
        </div>
        <PhoneNote />
        <KeepAfterGraduation value={me.keepAfterGraduation} />
        <Note>アカウントは、卒業予定の年度が終わって1か月後に消えます。あとからプロフィールで変えられます。</Note>
        <div className="flex justify-end"><Button href="/join">登録する</Button></div>
      </div>
    </main>
  );
}
