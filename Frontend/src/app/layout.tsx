import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "サークル書類管理システム",
  description: "学生課に出す書類を、様式どおりの PDF で作るシステム",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="ja" className="h-full antialiased">
      <body className="min-h-full flex flex-col text-sm leading-relaxed">{children}</body>
    </html>
  );
}
