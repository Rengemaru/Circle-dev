import { CircleGate } from "@/components/gates";

// サークルの中の画面。そのサークルの部員（と全体の管理者）だけが開ける。ほかの人には 404。
export default function CircleLayout({ children }: { children: React.ReactNode }) {
  return <CircleGate>{children}</CircleGate>;
}
