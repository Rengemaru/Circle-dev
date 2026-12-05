import { AdminGate } from "@/components/gates";

// サークルの管理の画面。部長・副部長（と全体の管理者）だけが開ける。一般の部員には 403。
export default function ManageLayout({ children }: { children: React.ReactNode }) {
  return <AdminGate>{children}</AdminGate>;
}
