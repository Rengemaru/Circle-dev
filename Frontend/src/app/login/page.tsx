import { Button, Note } from "@/components/ui";

export default function LoginPage() {
  return (
    <main className="flex min-h-screen items-center justify-center p-5">
      <div className="w-full max-w-[440px] space-y-4 rounded-xl border border-line bg-surface p-7 text-center md:p-10">
        <h1 className="text-lg font-bold md:text-2xl">サークル書類管理システム</h1>
        <p className="text-sub">学生課に出す書類を、様式どおりの PDF で作ります。</p>
        <div className="pt-2"><Button href="/register" full>Microsoft アカウントでログイン</Button></div>
        <Note>大学のアカウント（@fukuyama-u.ac.jp）だけ使えます。</Note>
      </div>
    </main>
  );
}
