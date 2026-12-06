#!/bin/sh
# 通しのテスト（Playwright）を、専用の Docker プロジェクトでまとめて動かす。README.md の「通しのテスト」を見る。
#
#   リポジトリの一番上で：  sh Frontend/e2e/run.sh                 … 全部の流れ
#                           sh Frontend/e2e/run.sh e2e/01-join.spec.ts … 1つの流れだけ（後ろは Playwright にそのまま渡す）
#
# 1. 専用のプロジェクト（既定は circle-e2e。ふだんの開発の DB とは別）で DB・Rails・Next.js を立ち上げる
# 2. DB の中身をまっさらにして、架空のデータを入れ直す（Backend/db/seeds/e2e.rb）
# 3. Playwright の公式イメージ（e2e）でテストを動かす。結果は Frontend/playwright-report と Frontend/test-results に出る
set -eu

PROJECT="${E2E_PROJECT:-circle-e2e}"
export FRONTEND_PORT="${E2E_FRONTEND_PORT:-3210}"
export BACKEND_PORT="${E2E_BACKEND_PORT:-3211}"
compose() { docker compose -p "$PROJECT" "$@"; }

compose up -d db backend frontend

echo "Rails が立ち上がるのを待っています（http://localhost:${BACKEND_PORT}/up）…"
tries=0
until curl -sf "http://localhost:${BACKEND_PORT}/up" > /dev/null; do
  tries=$((tries + 1))
  if [ "$tries" -gt 150 ]; then
    echo "Rails が立ち上がりませんでした。docker compose -p $PROJECT logs backend を見てください" >&2
    exit 1
  fi
  sleep 2
done

compose exec -T -e E2E_RESET=1 backend bin/rails runner db/seeds/e2e.rb
compose run --rm e2e npx playwright test "$@"
