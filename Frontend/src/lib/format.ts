// 画面に出す言葉と日付の形。API は日時を UTC で返すので、ここで日本時間に直す。
import type { FormMark, RoleKind } from "./types";

const parts = (iso: string) => {
  const formatted = new Intl.DateTimeFormat("ja-JP", {
    timeZone: "Asia/Tokyo", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  }).formatToParts(new Date(iso));
  const pick = (type: string) => formatted.find((p) => p.type === type)?.value ?? "";
  return { date: `${pick("year")}-${pick("month")}-${pick("day")}`, time: `${pick("hour")}:${pick("minute")}` };
};

export const formatDate = (iso: string | null | undefined) => (iso ? parts(iso).date : "");
export const formatDateTime = (iso: string | null | undefined) => {
  if (!iso) return "";
  const p = parts(iso);
  return `${p.date} ${p.time}`;
};

export const roleLabel: Record<RoleKind, string> = { president: "部長", vice_president: "副部長", treasurer: "会計", other: "その他" };
export const rolesText = (roles: RoleKind[]) => (roles.length ? roles.map((r) => roleLabel[r]).join("・") : "部員");

export const formMarkLabel: Record<FormMark, string> = { not_applicable: "—", not_yet: "まだ", listed: "届に載せた", submitted: "提出ずみ" };

// 氏名が空の人（初回登録の前の人など）
export const personName = (name: string | null | undefined) => name || "（氏名なし）";
