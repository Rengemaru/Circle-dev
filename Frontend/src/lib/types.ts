// API の返事の形。項目名は API と同じ snake_case（src/lib/api.ts の決まり）。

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
export type MyJoinRequest = { id: string; circle_id: string; circle_name: string; status: "pending" };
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
