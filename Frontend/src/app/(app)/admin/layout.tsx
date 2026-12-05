import { SuperAdminGate } from "@/components/gates";

// 全体の管理の画面。全体の管理者だけが開ける（API も全体の管理者のほかには 403 を返す）。
export default function AdminLayout({ children }: { children: React.ReactNode }) {
  return <SuperAdminGate>{children}</SuperAdminGate>;
}
