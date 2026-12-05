// 操作の記録を、画面に出す言葉にする。
// action の名前の一覧の正は Backend/app/controllers/concerns/auditing.rb。知らない名前は、そのまま出す。
import { roleLabel } from "./format";
import type { AuditLog, RoleKind } from "./types";

export const auditActions: Record<string, string> = {
  accept_join_request: "入部申請を受理",
  reject_join_request: "入部申請を却下",
  delete_join_request: "入部申請の履歴を消した",
  block_user: "ブロックした",
  unblock_user: "ブロックを外した",
  withdraw_member: "退部にした",
  mark_submitted: "届を「提出ずみ」にした",
  change_officers: "役員を変更",
  update_circle: "サークルの設定を直した",
  add_advisor: "顧問を足した",
  update_advisor: "顧問を直した",
  remove_advisor: "顧問を外した",
  confirm_document: "書類を確定",
  unconfirm_document: "確定を取り消し",
  delete_document: "書類を消した",
  revert_document: "過去の版に戻した",
  duplicate_document: "書類を複製した",
};

// 全体の管理（/admin/...）の操作。全体の操作の記録にだけ出る。
export const adminAuditActions: Record<string, string> = {
  create_circle: "サークルを作った",
  suspend_circle: "サークルを止めた",
  resume_circle: "サークルを再開した",
  assign_officers: "管理者を指定",
  suspend_user: "利用者を停止",
  resume_user: "利用者を再開",
  view_phone: "電話番号を見た",
  update_settings: "設定を変えた",
};

export const auditActionLabel = (action: string) => auditActions[action] ?? adminAuditActions[action] ?? action;

const text = (value: unknown) => (typeof value === "string" || typeof value === "number" ? String(value) : "");
const fieldLabel: Record<string, string> = { room_number: "部室番号", short_name: "略称", name: "氏名", title: "職名", phone: "電話番号", position: "並び順" };

// 「対象」の欄。detail の中身は操作ごとに違う。
export function auditTarget(log: AuditLog): string {
  const d = log.detail ?? {};
  switch (log.action) {
    case "mark_submitted": {
      const count = Array.isArray(d.membership_ids) ? d.membership_ids.length : 0;
      return `${d.form === "withdrawal" ? "退部届" : "入部届"} ・ ${count} 人`;
    }
    case "change_officers":
    case "assign_officers": {
      const after = Array.isArray(d.after) ? (d.after as { kind: RoleKind; user_name: string | null }[]) : [];
      return after.length ? after.map((o) => `${roleLabel[o.kind] ?? o.kind}：${o.user_name ?? "—"}`).join("、") : "役員なし";
    }
    case "update_circle": {
      const changes = (d.changes ?? {}) as Record<string, { before: unknown; after: unknown }>;
      return Object.entries(changes).map(([key, c]) => `${fieldLabel[key] ?? key}：${text(c.before) || "（空）"} → ${text(c.after) || "（空）"}`).join("、");
    }
    case "update_advisor": {
      const changed = Array.isArray(d.changed) ? (d.changed as string[]).map((key) => fieldLabel[key] ?? key).join("・") : "";
      return `${text(d.name)}${changed ? `（${changed}）` : ""}`;
    }
    case "withdraw_member": {
      const roles = Array.isArray(d.removed_roles) ? (d.removed_roles as RoleKind[]).map((r) => roleLabel[r] ?? r).join("・") : "";
      return `${text(d.user_name)}${roles ? `（${roles}からも外れた）` : ""}`;
    }
    case "suspend_user":
    case "view_phone":
      return `${text(d.user_name)}${d.student_id ? `（${text(d.student_id)}）` : ""}${d.reason ? ` ・ 理由：${text(d.reason)}` : ""}`;
    case "resume_user":
      return `${text(d.user_name)}${d.student_id ? `（${text(d.student_id)}）` : ""}`;
    case "update_settings": {
      const years = (d.retention_years ?? {}) as { before?: unknown; after?: unknown };
      return `保存期限：${text(years.before)} 年 → ${text(years.after)} 年`;
    }
    default:
      return text(d.user_name) || text(d.name) || text(d.title);
  }
}
