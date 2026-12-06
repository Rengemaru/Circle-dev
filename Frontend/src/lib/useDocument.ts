"use client";

import { useDocumentCircle } from "./circle";
import type { DocumentDetail, DocumentKindDetail } from "./documents";
import { useApi } from "./useApi";

// 書類（GET /documents/:id）と、その書類が今使う定義ファイル（GET /circles/:circle_id/document_kinds/:kind?version=）を読む。
// 確定していない書類は、新しい版の定義ファイルがあれば、API が切り替えた template_set で返す（template_change に増えた欄・なくなった欄）。
export function useDocument(id: string) {
  const doc = useApi<{ document: DocumentDetail }>(`/documents/${id}`);
  const document = doc.data?.document;
  useDocumentCircle(document?.circle_id);
  const kind = useApi<{ document_kind: DocumentKindDetail }>(
    document ? `/circles/${document.circle_id}/document_kinds/${document.kind}?version=${document.template_set}` : null,
    { keepPrevious: true },
  );
  const definition = document && kind.data?.document_kind.kind === document.kind ? kind.data.document_kind.definition : undefined;
  return {
    document,
    definition,
    error: doc.error ?? kind.error,
    loading: !document || !definition,
    reload: doc.reload,
  };
}
