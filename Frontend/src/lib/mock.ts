// モックデータの入口。まだ API につないでいない画面（ホームの中身、書類、全体の管理）だけが使う。
// つないだ画面（入口、プロフィール、サークルの管理、ナビ）は、ここではなく src/lib/api.ts を通して API を読む。
// 残りの画面をつないだら、この file と src/mock を消す。
import meta from "@/mock/meta.json";
import me from "@/mock/me.json";
import circles from "@/mock/circles.json";
import joinRequests from "@/mock/joinRequests.json";
import members from "@/mock/members.json";
import documentKinds from "@/mock/documentKinds.json";
import events from "@/mock/events.json";
import documents from "@/mock/documents.json";
import activity from "@/mock/activity.json";
import eventApplication from "@/mock/eventApplication.json";
import versions from "@/mock/versions.json";
import auditLogs from "@/mock/auditLogs.json";
import users from "@/mock/users.json";
import settings from "@/mock/settings.json";

export type Member = (typeof members)[number];
export type Doc = (typeof documents)[number];
export type Todo = { tone: "warning" | "info"; label: string; text: string; action: string; href: string };

export const getToday = () => meta.today;
export const getCurrentMembership = () => me.memberships.find((m) => m.circleId === me.currentCircleId)!;
export const isCircleAdmin = () => getCurrentMembership().circleAdmin;
export const getCircles = () => circles;
export const getMembers = () => members.filter((m) => !m.withdrawnAt);
export const getWithdrawnMembers = () => members.filter((m) => m.withdrawnAt);
export const getDocumentKinds = () => documentKinds.filter((k) => !k.adminOnly || isCircleAdmin());
export const getDocuments = () => documents;
// 知らない番号は undefined（画面は 404 を出す）。
export const getDocument = (id: string) => documents.find((d) => d.id === id);
export const getDrafts = () => documents.filter((d) => d.status === "draft").slice(0, 5);
export const getActivity = () => activity.slice(0, 4);
export const getEventApplication = () => eventApplication;
// セクションの名前（「5 行動予定」）から、入力画面の中の場所の名前（「s5」）を作る。
export const sectionAnchor = (title: string) => `s${title.split(" ")[0]}`;
// 入力もれのあるセクション。入力画面の点の印と、確認画面の「入力もれ」で同じ判定を使う。
export const getMissingSections = () => [...new Set(eventApplication.missing.map((m) => m.section))];
// 「確定を取り消す」「書類を消す」を出してよい人（部長・副部長と全体の管理者）。
export const canManageDocuments = () => isCircleAdmin() || me.superAdmin;
export const getVersions = () => versions;
export const getAllAuditLogs = () => auditLogs;
export const getUsers = () => users;
export const getSettings = () => settings;

// ホームの「やること」。役割ごとに中身が変わる。base は今のサークルの URL（/circles/:circle_id）。
export function getTodos(base: string): Todo[] {
  const todos: Todo[] = [];
  const doc = (id: string | null) => documents.find((d) => d.id === id);
  const short = (d: string) => d.slice(5);
  for (const e of events) {
    const report = doc(e.reportId);
    if (e.end < meta.today && doc(e.applicationId)?.status === "confirmed" && report?.status !== "confirmed") {
      todos.push({ tone: "warning", label: "報告がまだ", text: `${e.name}の報告がまだです（${short(e.end)} に終了）`, action: "報告を書く", href: `/documents/${report?.id ?? e.applicationId}/edit` });
    }
  }
  for (const e of [...events].sort((a, b) => a.start.localeCompare(b.start))) {
    const app = doc(e.applicationId);
    if (app && app.status !== "confirmed") {
      todos.push({ tone: "warning", label: "未確定", text: `${e.name}の申請が確定していません（行事は ${short(e.start)}）`, action: "続きを書く", href: `/documents/${app.id}/edit` });
    }
  }
  if (isCircleAdmin()) {
    if (joinRequests.length) todos.push({ tone: "info", label: "入部申請", text: `入部申請が ${joinRequests.length} 件あります`, action: "部員の管理へ", href: `${base}/manage/members` });
    const noEntry = getMembers().filter((m) => m.entryForm === "none").length;
    if (noEntry) todos.push({ tone: "info", label: "入部届", text: `入部届がまだの人が ${noEntry} 人います`, action: "新入部員登録届を作る", href: `${base}/documents/new` });
    const noWithdrawal = getWithdrawnMembers().filter((m) => m.withdrawalForm === "none").length;
    if (noWithdrawal) todos.push({ tone: "info", label: "退部届", text: `退部届がまだの人が ${noWithdrawal} 人います`, action: "退部届を作る", href: `${base}/documents/new` });
  }
  if (me.superAdmin) {
    const noAdmin = circles.filter((c) => c.status === "no_admin").length;
    if (noAdmin) todos.push({ tone: "info", label: "管理者なし", text: `管理者がいないサークルが ${noAdmin} つあります`, action: "サークルの一覧へ", href: "/admin/circles" });
  }
  return todos;
}
