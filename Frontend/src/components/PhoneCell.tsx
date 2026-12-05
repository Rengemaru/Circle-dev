"use client";

import { useState } from "react";
import ConfirmButton from "./ConfirmButton";
import { Actions, Field, Note, buttonClass } from "./ui";

// 利用者の一覧の電話番号。理由を入れると表示され、「隠す」か、画面を開き直すと非表示に戻る。
// 見た記録は、見たときに1回だけ残る（隠しても記録は増えない）。
export default function PhoneCell({ name, studentId, phone, initiallyShown }: { name: string; studentId: string; phone: string; initiallyShown: boolean }) {
  const [shown, setShown] = useState(initiallyShown);
  if (shown) {
    return (
      <Actions>
        <span>{phone}</span>
        <span className="text-xs text-sub">表示中</span>
        <button type="button" className={buttonClass("link")} onClick={() => setShown(false)}>隠す</button>
      </Actions>
    );
  }
  return (
    <Actions>
      <span className="text-xs text-sub">非表示</span>
      <ConfirmButton label="理由を入れて見る" variant="link" title="電話番号を見る" confirmLabel="電話番号を見る" onConfirm={() => setShown(true)}>
        <p className="font-medium">{name}（{studentId}）</p>
        <Field label="見る理由" />
        <Field label="操作した人の名前" />
        <Note>見るたびに理由と操作した人の名前を記録します。</Note>
      </ConfirmButton>
    </Actions>
  );
}
