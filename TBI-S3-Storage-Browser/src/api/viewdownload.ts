import { apiClient } from "./client";

export const FileViewDownloadAPI = {
  // ── existing (unchanged) ──────────────────────────────
  getSignedUrl(key: string[], mode: 'view' | 'download', owner_id?: string) {
    return apiClient
      .post('/signedUrl', { key, mode, owner_id })
      .then(res => res.data.url);
  },

  // ── NEW 1: start the folder zip job ──────────────────
  startFolderZip(folderKey: string, owner_id?: string): Promise<{
    job_id?: string;
    status: string;   // "PENDING" or "EMPTY"
  }> {
    return apiClient
      .post('/signedUrl', {
        mode: 'download-folder',
        folder_key: folderKey,
        owner_id,
      })
      .then(res => res.data);
  },

  // ── NEW 2: check if the zip is ready ─────────────────
  getFolderZipStatus(jobId: string): Promise<{
    status: string;   // PENDING / RUNNING / READY / FAILED / EMPTY
    url?: string;
    err?: string;
  }> {
    return apiClient
      .post('/signedUrl', {
        mode: 'download-folder-status',
        job_id: jobId,
      })
      .then(res => res.data);
  },
};
