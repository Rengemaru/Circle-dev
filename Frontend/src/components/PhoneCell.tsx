"use client";

import { useState } from "react";
import { api, fieldErrors, type ApiError } from "@/lib/api";
import { personName } from "@/lib/format";
import { OperatorNameField, ReasonField } from "./admin";
import ConfirmButton from "./ConfirmButton";
import { Actions, Note, buttonClass } from "./ui";

// 利用者の一覧の電話番号（POST /admin/users/:id/phone_views）。理由と操作した人の名前を入れると表示される。
// 番号はこの画面の中だけで持つ。「隠す」を押すか、画面を開き直すと非表示に戻る（どこにも覚えない）。
// 見た記録は、見るたびに1回残る（隠しても記録は増えない）。
export default function PhoneCell({ user }: { user: { id: string; name: string | null; student_id: string | null } }) {
  const [phone, setPhone] = useState<string | null | undefined>(undefined);
  const [reason, setReason] = useState("");
  const [operator, setOperator] = useState("");

  if (phone !== undefined) {
    return (
      <Actions>
        <span>{phone ?? "（登録なし）"}</span>
        <span className="text-xs text-sub">表示中</span>
        <button type="button" className={buttonClass("link")} onClick={() => setPhone(undefined)}>隠す</button>
      </Actions>
    );
  }
  return (
    <Actions>
      <span className="text-xs text-sub">非表示</span>
      <ConfirmButton
        label="理由を入れて見る"
        variant="link"
        title="電話番号を見る"
        confirmLabel="電話番号を見る"
        onOpen={() => { setReason(""); setOperator(""); }}
        errorFields={["reason", "operator_name"]}
        onConfirm={async () => {
          const result = await api<{ phone: string | null }>("POST", `/admin/users/${user.id}/phone_views`, { reason, operator_name: operator });
          setPhone(result.phone);
        }}
      >
        {(error: ApiError | null) => {
          const errors = fieldErrors(error);
          return (
            <>
              <p className="font-medium">{personName(user.name)}{user.student_id && `（${user.student_id}）`}</p>
              <ReasonField label="見る理由" value={reason} onChange={setReason} error={errors.reason} />
              <OperatorNameField value={operator} onChange={setOperator} error={errors.operator_name} />
              <Note>見るたびに、理由と操作した人の名前と日時を操作の記録に残します。</Note>
            </>
          );
        }}
      </ConfirmButton>
    </Actions>
  );
}
