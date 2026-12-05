import { SuperAdminGate } from "@/components/gates";

// 全体の管理の画面。全体の管理者だけが開ける。中身はまだモック（データは src/mock の JSON）。
export default function AdminLayout({ children }: { children: React.ReactNode }) {
  return <SuperAdminGate>{children}</SuperAdminGate>;
}
