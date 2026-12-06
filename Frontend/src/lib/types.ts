// API の返事の形。項目名は API と同じ snake_case（src/lib/api.ts の決まり）。
import type { DocumentSummary } from "./documents";

export type RoleKind = "president" | "vice_president" | "treasurer" | "other";

export type MeUser = {
  id: string;
  email: string;
  student_id: string | null;
  name: string | null;
  phone: string | null;
  graduation_year: number | null;
  keep_after_graduation: boolean | null;
  registered: boolean;
  super_admin: boolean;
  suspended: boolean;
};
export type MeCircle = { id: string; name: string; roles: RoleKind[]; admin: boolean };
// 入部申請の状態。サークルごとに一番新しい申請（申請中か却下）。attempt は何回目の申請か。decided_at は却下のときだけ。
export type MyJoinRequest = {
  id: string;
  circle_id: string;
  circle_name: string;
  status: "pending" | "rejected";
  attempt: number;
  created_at: string;
  decided_at: string | null;
};
export type Me = { user: MeUser; circles: MeCircle[]; join_requests: MyJoinRequest[] };

export type Paged = { page: number; per: number; total: number };

export type UserSummary = { id: string; student_id: string | null; name: string | null };

export type CircleName = { id: string; name: string };
export type Circle = { id: string; name: string; short_name: string | null; room_number: string | null; status: "active" | "inactive" };

export type FormMark = "not_applicable" | "not_yet" | "listed" | "submitted";
export type Member = {
  membership_id: string;
  user: UserSummary;
  roles: RoleKind[];
  joined_at: string;
  withdrawn_at: string | null;
  entry_form: FormMark;
  withdrawal_form: FormMark;
};

export type JoinRequest = {
  id: string;
  circle_id: string;
  status: "pending" | "accepted" | "rejected";
  attempt: number;
  user: UserSummary;
  decided_by_name: string | null;
  decided_at: string | null;
  created_at: string;
};

export type Block = { id: string; circle_id: string; user: UserSummary; blocked_by_name: string | null; created_at: string };

export type Officer = { id: string; kind: RoleKind; title: string | null; position: number; membership_id: string; user: UserSummary };

export type Advisor = { id: string; circle_id: string; name: string; title: string | null; position: number; phone?: string | null };

export type AuditLog = {
  id: string;
  action: string;
  actor_id: string | null;
  actor_name: string | null;
  operator_name: string | null;
  target_type: string | null;
  target_id: string | null;
  detail: Record<string, unknown>;
  created_at: string;
};

export type Department = { code: string; faculty: string; department: string };

// ホーム（GET /circles/:circle_id/home）。「やること」の判定は API がやり、画面は並べるだけ。
export type HomeEvent = { id: string; name: string; start_at: string | null; end_at: string | null };
export type HomeTodo =
  | { type: "join_requests" | "entry_forms" | "withdrawal_forms"; count: number }
  | { type: "event_report"; event: HomeEvent; report: { id: string; kind: string; status: "draft" } | null }
  | { type: "unconfirmed_application"; document: { id: string; kind: string; title: string | null }; event_id: string | null; start_at: string | null }
  | { type: "circles_without_admin"; count: number; circles: { id: string; name: string; status: Circle["status"] }[] };
export type HomeActivity = {
  document: { id: string; kind: string; kind_name: string | null; title: string | null };
  number: number;
  kind: "save" | "confirm";
  message: string | null;
  author: { id: string | null; name: string | null };
  created_at: string;
};
export type CircleHome = {
  circle: { id: string; name: string; status: Circle["status"] };
  role: "member" | "admin" | "super_admin";
  todos: HomeTodo[];
  drafts: DocumentSummary[];
  drafts_total: number;
  recent_activity: HomeActivity[];
};

// 全体の管理（/admin/...）
export type AdminCircle = Circle & {
  member_count: number;
  has_admin: boolean;
  admins: { kind: RoleKind; user: UserSummary }[];
  officers: Officer[]; // 役員の並び全部（会計・その他も。並び順）
  created_at: string;
};
export type AdminUser = {
  id: string;
  email: string;
  student_id: string | null;
  name: string | null;
  registered: boolean;
  super_admin: boolean;
  suspended: boolean;
  suspended_at: string | null;
  circles: { id: string; name: string; roles: RoleKind[] }[];
  created_at: string;
};
export type AdminAuditLog = AuditLog & { circle_id: string | null; circle_name: string | null };
// 全体の記録の「誰が」で絞るための一覧（GET /admin/audit_logs/actors）。count はその人の記録の数
export type AuditActor = { id: string; name: string | null; count: number };

// 開発用のログイン口で選べる利用者（GET /auth/dev_users。開発とテストだけ）
export type DevUser = {
  email: string;
  name: string | null;
  student_id: string | null;
  registered: boolean;
  super_admin: boolean;
  suspended: boolean;
  circles: { id: string; name: string; roles: RoleKind[] }[];
};
