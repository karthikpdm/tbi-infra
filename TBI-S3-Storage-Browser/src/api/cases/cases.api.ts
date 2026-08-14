import { apiClient } from "../client";
import {
  Case,
  CreateCasePayload,
  EvidenceListResponse,
  EvidenceCreatePayload,
  ShareCaseToPayload,
  ShareExternalPayload,
  ReceivedCase,
  OrgMetricsQuery,
  OrgConfig,
} from "./cases.types";

export interface DeletedCase {
  user_name: string;
  case_number: string;
  case_title: string;
  case_agents: string;
  jurisdiction: string[];
  division: string;
  unit: string;
  squad?: string;
  email: string;
  size?: number;
  deleted_at?: string;
  is_deleted?: boolean;
}

export interface CaseSoftDeleteResult {
  message: string;
  updated: string[];
  failed: { item: string; reason: string }[];
}

export interface CaseRestoreResult {
  restored: string[];
  failed: { item: string; reason: string }[];
}

export const CasesAPI = {
  getAll(user_id?: string): Promise<Case[]> {
    return apiClient.get('/cases', { params: user_id ? { user_id } : undefined }).then(res => res.data);
  },

  createCase(payload: CreateCasePayload): Promise<Case> {
    return apiClient.put("/cases", payload).then((res) => res.data);
  },
  
  updateCaseMetadata(payload: {
    case_number: string;
    case_title: string;
    jurisdiction: string;   // JSON stringified array
    case_agents: string;
    division: string;
    unit?: string;
    squad?: string;
  }): Promise<void> {
    return apiClient.patch("/cases/metadata", payload).then((res) => res.data);
  },

  softDelete(case_numbers: string[]): Promise<CaseSoftDeleteResult> {
    return apiClient.patch('/cases/soft-delete', { case_numbers }).then((res) => res.data);
  },

  getDeletedCases(): Promise<DeletedCase[]> {
    return apiClient.get('/cases/recycle-bin').then((res) => res.data);
  },

  restoreCases(case_numbers: string[]): Promise<CaseRestoreResult> {
    return apiClient.patch('/cases/restore', { case_numbers }).then((res) => res.data);
  },

  shareCaseTo(payload: ShareCaseToPayload[]): Promise<void> {
    return apiClient.post("/share-case-to", payload).then((res) => res.data);
  },

  shareExternal(payload: ShareExternalPayload): Promise<void> {
    return apiClient.post("/share-external", payload).then((res) => res.data);
  },

  getReceivedCaseByUser(userId: string): Promise<ReceivedCase> {
    return apiClient
      .get("/get-received-case", { params: { user_id: userId } })
      .then((res) => res.data);
  },

  getConfig(): Promise<OrgConfig> {
    return apiClient.get("/cases/config").then((res) => res.data);
  },

  getCaseEvidence(caseNumber: string, cursor?: string): Promise<EvidenceListResponse> {
    const params = cursor ? { cursor } : {};
    return apiClient
      .get(`/cases/${caseNumber}/evidence`, { params })
      .then((res) => res.data);
  },

  createEvidence(caseNumber: string, payload?: EvidenceCreatePayload): Promise<void> {
    return apiClient
      .post(`/cases/${caseNumber}/evidence`, { payload })
      .then((res) => res.data);
  },

  deleteEvidence(caseNumber: string, objectKeys: string[]): Promise<void> {
    return apiClient
      .delete(`/cases/${caseNumber}/evidence`, { data: { objectKeys } })
      .then((res) => res.data);
  },


  /**
   * Start or Retry Transcription for an AUDIO/VIDEO file.
   * Backend expects file_name_path (DDB sort key) and optional force flag.
   *
   * Route: POST /cases/{caseNumber}/evidence/transcribe
   */

  startTranscribe(
    caseNumber: string,
    fileNamePath: string,
    force: boolean = false,
    enhanced: boolean = false
  ): Promise<any> {
    return apiClient
      .post(`/cases/${caseNumber}/evidence/transcribe`, {
        file_name_path: fileNamePath,
        force,
        enhanced,
      })
      .then((res) => res.data);
  },

  startTranslate(
    caseNumber: string,
    fileNamePath: string,
    targetLang: string,
    force: boolean = false
  ): Promise<any> {
    return apiClient
      .post(`/cases/${caseNumber}/evidence/translate`, {
        file_name_path: fileNamePath,
        targetLang,
        force,
      })
      .then((res) => res.data);
  },


  getOrgMetrics(query: OrgMetricsQuery): Promise<unknown> {
    return apiClient
      .get("/cases/metrics/org", { params: query })
      .then((res) => res.data);
  },

  linkEvidenceToCases(
    sourceCaseNumber: string,
    evidenceNumber: string,
    targetCaseNumbers: string[]
  ): Promise<void> {
    return apiClient
      .post(`/cases/${sourceCaseNumber}/evidence/${evidenceNumber}/link`, {
        target_case_numbers: targetCaseNumbers,
      })
      .then((res) => res.data);
  },

  getLinkedCasesForEvidence(caseNumber: string, evidenceNumber: string): Promise<string[]> {
    return apiClient
      .get(`/cases/${caseNumber}/evidence/${evidenceNumber}/links`)
      .then((res) => res.data);
  },
};