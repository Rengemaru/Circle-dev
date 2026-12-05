import type { NextConfig } from "next";

// 画面と API を同じ住所にする（Notion「認証の設計」2-3）。
// 開発では、/api への呼び出しを Next.js が Rails へ中継する。こうすると Cookie がそのまま使え、CORS の設定が要らない。
// 中継先は API_PROXY_TARGET で決まる（docker compose は http://backend:3000。書かなければ PC で直接動かす Rails の 3001 番）。
// 本番は、前に置く Caddy か nginx が /api を Rails に流す。
const apiProxyTarget = process.env.API_PROXY_TARGET ?? "http://localhost:3001";

const nextConfig: NextConfig = {
  cacheComponents: true,
  partialPrefetching: true,
  experimental: {
    // ログイン後の画面は、本人（GET /me）とサークルの権限を確かめてから中身を出す（src/lib/session.tsx、src/components/gates.tsx）。
    // 確かめが済むまで中身を描かないので、Next.js の「どの画面も先に描けるか」の自動の検査（開発のときだけ）には合わない。
    // 検査は、instant を書いた画面だけにする。
    instantInsights: { validationLevel: "manual-warning" },
  },
  async rewrites() {
    return [{ source: "/api/:path*", destination: `${apiProxyTarget}/api/:path*` }];
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
