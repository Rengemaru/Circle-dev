// API（Rails の /api/v1）を呼ぶ共通の部品。画面はここだけを通して API を呼ぶ。
//
// - 画面と API は同じ住所（/api は Next.js が Rails へ中継する。next.config.ts）。
//   そのため Cookie はブラウザが自動で付け、CORS の設定は要らない。
// - 項目名は API の snake_case のまま使う（変換しない）。DB の列名・書類の定義ファイルと同じ名前で、
//   変換の部品を持たずに済むため。型は src/lib/types.ts。
// - 失敗は全部 ApiError にそろえる。API のエラーの形は { error: { code, message, details } }。
//   通信そのものの失敗（サーバーに届かない）は status 0・code "network" にする。

// 書類の 422 では、表の何行目・どの列か（row・column）と、自動で入る欄の印（auto と、値の出どころ source。例 circle.name）が付くことがある
export type ApiErrorDetail = { field: string; code: string; message: string; row?: number; column?: string; auto?: boolean; source?: string };

export class ApiError extends Error {
  constructor(
    public status: number,
    public code: string,
    message: string,
    public details: ApiErrorDetail[] = [],
  ) {
    super(message);
  }
}

const BASE = "/api/v1";

export async function api<T = unknown>(method: "GET" | "POST" | "PATCH" | "PUT" | "DELETE", path: string, body?: unknown): Promise<T> {
  let response: Response;
  try {
    response = await fetch(BASE + path, {
      method,
      credentials: "same-origin",
      headers: body === undefined ? { Accept: "application/json" } : { Accept: "application/json", "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  } catch {
    throw new ApiError(0, "network", "通信に失敗しました。つながっているかを確かめて、もう一度試してください。");
  }
  if (response.status === 204) return undefined as T;
  const json = await response.json().catch(() => null);
  if (response.ok) return json as T;
  const error = json?.error;
  throw new ApiError(
    response.status,
    error?.code ?? "unknown",
    error?.message ?? `うまくいきませんでした（${response.status}）。時間をおいて、もう一度試してください。`,
    Array.isArray(error?.details) ? error.details : [],
  );
}

// ?a=1&b=2 を作る。空の値は付けない。
export function query(params: Record<string, string | number | boolean | null | undefined>): string {
  const search = new URLSearchParams();
  for (const [key, value] of Object.entries(params)) {
    if (value !== null && value !== undefined && value !== "") search.set(key, String(value));
  }
  const text = search.toString();
  return text ? `?${text}` : "";
}

export const asApiError = (error: unknown): ApiError =>
  error instanceof ApiError ? error : new ApiError(0, "unknown", "うまくいきませんでした。もう一度試してください。");

// Rails のモデルの入力エラーは、今は英語の文で返る（例：Name can't be blank。API に日本語の設定がまだない）。
// 英語だけの文のときは、理由の名前（code）から日本語の文にする。日本語で返ってきた文は、そのまま出す。
const reasonText: Record<string, string> = {
  blank: "入力してください",
  inclusion: "選んでください",
  invalid: "形が正しくありません",
  taken: "すでに使われています",
  too_long: "長すぎます",
  too_short: "短すぎます",
  not_a_number: "数字で入れてください",
  not_an_integer: "整数で入れてください",
  greater_than: "値が小さすぎます",
  greater_than_or_equal_to: "値が小さすぎます",
  less_than: "値が大きすぎます",
  less_than_or_equal_to: "値が大きすぎます",
};
export const detailMessage = (detail: ApiErrorDetail) =>
  /^[\x20-\x7e]*$/.test(detail.message) ? (reasonText[detail.code] ?? "入力を確かめてください") : detail.message;

// 入力エラー（422 の details）を「項目名 → 理由」にする。入力欄の下に出すために使う。
export function fieldErrors(error: ApiError | null | undefined): Record<string, string> {
  const result: Record<string, string> = {};
  for (const detail of error?.details ?? []) {
    if (!result[detail.field]) result[detail.field] = detailMessage(detail);
  }
  return result;
}

// ログイン後に戻る先。自分のサイトのパスだけ許す（Rails の ReturnTo と同じ決まり）。
export function safeReturnTo(value: string | null | undefined): string {
  if (!value || !value.startsWith("/") || value.startsWith("//") || value.startsWith("/\\") || value.startsWith("/api/")) return "/";
  if (/[\\\s\u0000-\u001f]/.test(value) || value.length > 2048) return "/";
  return value;
}
