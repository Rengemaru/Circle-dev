// 自動で入る欄（団体名・顧問・代表者・役員の一覧など）が様式の枠に入らず 422 になったときの、直し方の文（TASK_23）。
// 422 の details に auto: true と source（値の出どころ。Backend の FormPackages::Catalog::SOURCES。例 circle.name）が付く。
// 部員が書類の画面では直せないので、「どこで・誰が直すか」を出し分ける。
//   学部・学科・氏名・電話番号 … その人のプロフィール（学部・学科は学生番号から決まる）
//   団体名                     … 全体の管理者（執行部）。団体名を変える画面はない
//   略称・部室番号・顧問       … 部長・副部長が「サークルの設定」で
//   役員の一覧の役名           … 部長・副部長が「役員の変更」で
import type { ApiErrorDetail } from "./api";

export type AutoFix = { what: string; how: string; profile?: boolean };

const PART_LABEL: Record<string, string> = { faculty: "学部", department: "学科", student_id: "学生番号", name: "氏名", phone: "電話番号" };
const LISTS: Record<string, string> = {
  "circle.officers": "役員の一覧",
  "circle.officer_rows": "役員の一覧",
  "circle.members": "部員の一覧",
  "circle.pending_entry": "入部届がまだの人の一覧",
  "circle.pending_withdrawal": "退部届がまだの人の一覧",
};

// 人の欄（学部・学科・氏名・電話番号）の直し方。who はその人（「あなた」「部長」「その人」）
function personHow(who: string, part: string): string {
  if (part === "faculty" || part === "department") return `${who}のプロフィールの学生番号から決まります。違っているときは、執行部（全体の管理者）に連絡してください。`;
  if (part === "student_id") return "学生番号は変えられません。執行部（全体の管理者）に相談してください。";
  return who === "あなた" ? `プロフィールで${PART_LABEL[part] ?? ""}を直します。` : `${who}に、プロフィールで${PART_LABEL[part] ?? ""}を直してもらってください。`;
}

export function autoFix(detail: ApiErrorDetail): AutoFix {
  const source = detail.source ?? "";
  const [head, part] = source.startsWith("circle.president.") ? ["circle.president", source.slice("circle.president.".length)] : source.split(".", 2);
  switch (source) {
    case "circle.name":
      return { what: "団体名", how: "団体名は執行部（全体の管理者）が管理しています。執行部に相談してください。" };
    case "circle.short_name":
      return { what: "団体名（略称）", how: "部長・副部長が「サークルの設定」で略称を直します。" };
    case "circle.room_number":
      return { what: "部室番号", how: "部長・副部長が「サークルの設定」で部室番号を直します。" };
    case "circle.advisor":
      return { what: "顧問", how: "部長・副部長が「サークルの設定」の顧問で直します。" };
  }
  if (head === "me" && part) return { what: `作った人の${PART_LABEL[part] ?? part}`, how: personHow("あなた", part), profile: part === "name" || part === "phone" };
  if (head === "circle.president" && part) return { what: `代表者（部長）の${PART_LABEL[part] ?? part}`, how: personHow("部長", part) };
  const list = LISTS[source];
  if (list) {
    const where = `${list}${detail.row ? `の${detail.row}行目` : ""}`;
    const column = detail.column ?? "";
    if (column in PART_LABEL) return { what: `${where}の${PART_LABEL[column]}`, how: personHow("その人", column) };
    if (column === "role" || column === "position" || column === "title")
      return { what: `${where}の役名`, how: "部長・副部長が「役員の変更」で直します。" };
    return { what: where, how: "氏名・電話番号はその人のプロフィールで、役名は部長・副部長が「役員の変更」で直します。" };
  }
  return { what: "自動で入る欄", how: "部長・副部長か、執行部（全体の管理者）に相談してください。" };
}

export const autoDetails = (details: ApiErrorDetail[] | undefined) => (details ?? []).filter((d) => d.auto);
