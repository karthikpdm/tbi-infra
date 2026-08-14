import { createContext, useContext, useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import UploadWorker from '../components/utils/UploadWorker'
import { useUser } from './UserContext';
import { CreateFolderAPI } from '../api/createfolder';
import { EvidenceAPI } from '../api/evidence/evidence.api';
import { CasesAPI } from '../api/cases/cases.api';
type UploadItem = {
  id: string;
  file: File;
  relativePath: string;
  progress: number;
  evidenceNumber: string;
  description: string;
  isPaused: boolean;
  status: "uploading" | "paused" | "error" | "completed";
  prefix: string,
  controller: {
    pause: () => void;
    resume: () => void;
    retry: () => void;
    cancel: () => void;
  };
};


type UploadFileItem = {
  file: File,
  relativePath: string,
  evidenceNumber: string,
  description: string,
}

type FolderMetadataMap = Record<string, { evidenceNumber: string; description: string }>;

interface UploadContextType {
  uploads: UploadItem[];
  addFiles: (files: UploadFileItem[], prefix: string, folderMetadata?: FolderMetadataMap) => void;  // prefix now required here
  updateIsPausedStatus: (id: string, isPaused: boolean) => void;
  updateProgress: (id: string, progress: number) => void;
  attachController: (id: string, controller: UploadItem['controller']) => void;
  updateStatus: (id: string, status: "uploading" | "paused" | "error" | "completed") => void;
  destinationPath: (prefix: string) => void,
  cancelUpload: (id: string) => void
}

const UploadContext = createContext<UploadContextType | null>(null);

const stripUserIdSegment = (prefix: string) => {
  const idx = prefix.indexOf('/');
  return idx === -1 ? '' : prefix.slice(idx + 1);
};

const getFolderPathsForRelativePath = (relativePath: string): string[] => {
  const segments = relativePath.split('/').filter(Boolean);
  segments.pop(); // drop the file name itself
  const paths: string[] = [];
  for (let i = 0; i < segments.length; i++) {
    paths.push(segments.slice(0, i + 1).join('/'));
  }
  return paths;
};

export const UploadProvider = ({ children }: { children: React.ReactNode }) => {
  const [uploads, setUploads] = useState<UploadItem[]>([]);
  const { userInfo } = useUser();
  const queryClient = useQueryClient();

  const ensureFoldersExist = async (
    files: UploadFileItem[],
    prefix: string,
    folderMetadata: FolderMetadataMap = {}
  ): Promise<Map<string, string>> => {
    const basePath = stripUserIdSegment(prefix);
    const caseNumber = basePath.split('/')[0];

    const resolvedPaths = new Map<string, string>();

    const folderPaths = new Set<string>();
    files.forEach((item) => {
      getFolderPathsForRelativePath(item.relativePath).forEach((p) => folderPaths.add(p));
    });
    if (folderPaths.size === 0) return resolvedPaths;

    const sortedFolderPaths = Array.from(folderPaths).sort(
      (a, b) => a.split('/').length - b.split('/').length
    );

    let createdAny = false;
    for (const folderPath of sortedFolderPaths) {
      const segments = folderPath.split('/');
      const folderName = segments[segments.length - 1];
      const parentSegments = segments.slice(0, -1);
      const parentOriginalPath = parentSegments.join('/');
      const resolvedParentSegment = parentOriginalPath
        ? (resolvedPaths.get(parentOriginalPath) ?? parentOriginalPath)
        : '';
      const parentPath = `${basePath}${resolvedParentSegment ? resolvedParentSegment + '/' : ''}`;

      try {
        const response = await CreateFolderAPI.createFolder({
          parent_path: parentPath,
          folder_name: folderName,
          user_name: userInfo.user_name,
          user_role: userInfo.customRoles[0],
          email: userInfo.email,
        });
        createdAny = true;

        const resolvedName: string = response?.data?.resolvedName ?? folderName;
        const resolvedPath = resolvedParentSegment ? `${resolvedParentSegment}/${resolvedName}` : resolvedName;
        resolvedPaths.set(folderPath, resolvedPath);

        const meta = folderMetadata[folderPath];
        if (meta && (meta.evidenceNumber || meta.description)) {
          try {
            const siblings = await EvidenceAPI.getEvidence(parentPath);
            const created = siblings.find((it) => it.type === 'FOLDER' && it.name === resolvedName);
            if (created) {
              await CasesAPI.createEvidence(caseNumber, {
                source_key: created.file_name_path,
                evidence_number: meta.evidenceNumber,
                description: meta.description,
                user_id: userInfo.user_id,
              });
            }
          } catch {
            // Best-effort: the folder still exists even if attaching metadata failed.
          }
        }
      } catch {
        // Best-effort: if creation fails, fall back to the original path so
        // the files still upload somewhere sensible rather than being dropped.
        resolvedPaths.set(folderPath, resolvedParentSegment ? `${resolvedParentSegment}/${folderName}` : folderName);
      }
    }

    if (createdAny) {
      queryClient.invalidateQueries({ queryKey: ['evidence'] });
    }

    return resolvedPaths;
  };


  const remapRelativePath = (relativePath: string, resolvedPaths: Map<string, string>) => {
    const segments = relativePath.split('/').filter(Boolean);
    const fileName = segments.pop();
    if (!fileName || segments.length === 0) return relativePath;
    const originalFolderPath = segments.join('/');
    const resolvedFolderPath = resolvedPaths.get(originalFolderPath) ?? originalFolderPath;
    return `${resolvedFolderPath}/${fileName}`;
  };

  const addFiles = (files: UploadFileItem[], prefix: string, folderMetadata?: FolderMetadataMap) => {
    const fileArray = Array.from(files);

    void (async () => {
      const resolvedPaths = await ensureFoldersExist(fileArray, prefix, folderMetadata);

      const newUploads = fileArray.map((item) => {
        const id = crypto.randomUUID();

        const controller = {
          pause: () => {},
          resume: () => {},
          retry: () => {},
          cancel: () => {}
        }
        return {
          id,
          file: item.file,
          relativePath: remapRelativePath(item.relativePath, resolvedPaths),
          evidenceNumber: item.evidenceNumber,
          description: item.description,
          progress: 0,
          isPaused: false,
          prefix,
          status: 'uploading' as const,
          controller
        }
      })

      setUploads((prev) => [...prev, ...newUploads]);
    })();
  };

  const updateProgress = (id: string, progress: number) => {
    setUploads(prev => prev.map(u => u.id === id ? { ...u, progress } : u))
  }

  const cancelUpload = (id: string) => {
    setUploads((prev) => prev.filter((u) => u.id !== id));
  }

  const updateIsPausedStatus = (id: string, isPaused: boolean) => {
    setUploads(prev => prev.map(u => u.id === id ? { ...u, isPaused } : u))
  }

  const attachController = (id: string, controller: UploadItem['controller']) => {
    setUploads(prev => prev.map(u => u.id === id ? { ...u, controller } : u))
  }

  const updateStatus = (id: string, status: "uploading" | "paused" | "error" | "completed") => {
    setUploads(prev => prev.map(u => u.id === id ? { ...u, status } : u))
  }

  const destinationPath = (_prefix: string) => {}

  return (
    <UploadContext.Provider value={{ uploads, addFiles, updateIsPausedStatus, updateProgress, attachController, updateStatus, destinationPath, cancelUpload }}>
      {children}
      {uploads.map(upload => (
        <UploadWorker key={upload.id} item={upload} />
      ))}
    </UploadContext.Provider>
  );
};


export const useUploadManager = () => {
  const ctx = useContext(UploadContext);
  if (!ctx) {
    throw new Error("useUploadManager must be used within UploadProvider");
  }
  return ctx;
};