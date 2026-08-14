import { useRef, useState, useEffect } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { FileUploadAPI } from "../api/fileupload";
import { createChunks } from "../components/utils/createChunks";
import { generateChecksum } from "../components/utils/generateChecksum";
import toast from "react-hot-toast";

interface UploadInput {
  file: File;
  key: string;
  metadata: Record<string, string>;
}

interface UploadResult {
  location: string;
  resolvedName?: string; 
  originalName?: string;
}

interface StoredUpload {
  uploadId: string;
  key: string;
  fileName: string;
  fileType: string;
  uploadedParts: {
    PartNumber: number;
    ETag: string;
    ChecksumSHA256: string;
  }[];
}

export function useFileUploader() {
  const [progress, setProgress] = useState(0);
  const [hasStoredUpload, setHasStoredUpload] = useState(false);

  const pauseRef = useRef(false);
  const controllersRef = useRef<AbortController[]>([]);
  const [isCompleted, setIsCompleted] = useState(false);

  const [isPaused, setIsPaused] = useState(false);
  const [isNetworkError, setIsNetworkError] = useState(false);
  const queryClient = useQueryClient();
  const currentUploadRef = useRef<{ uploadId: string; key: string } | null>(null);

  const pause = () => {
    if (pauseRef.current) return;
    pauseRef.current = true;
    setIsPaused(true);
    controllersRef.current.forEach(c => {
      try { c.abort(); } catch { /* ignore */ }
    });
    controllersRef.current = [];
  };

  const resume = () => {
    pauseRef.current = false;
    setIsPaused(false);
  };

  async function runWithLimit(tasks: (() => Promise<void>)[], limit: number) {
    let index = 0;
    const workers = Array.from({ length: limit }).map(async () => {
      while (true) {
        if (index >= tasks.length) break;
        const currentIndex = index++;
        await uploadWithRetry(tasks[currentIndex]);
      }
    });
    await Promise.all(workers);
  }

  async function uploadWithRetry(task: () => Promise<void>, retries = 3) {
    let attempt = 0;
    while (attempt < retries) {
      while (pauseRef.current) {
        await new Promise(r => requestAnimationFrame(r));
      }
      try {
        return await task();
      } catch (error) {
        const err = error as { name?: string; message?: string };
        if (err?.name === "TypeError" || err?.message === "Failed to fetch") {
          pauseRef.current = true;
          setIsPaused(true);
          setIsNetworkError(true);
        }
        if (pauseRef.current) {
          while (pauseRef.current) {
            await new Promise(r => requestAnimationFrame(r));
          }
          continue;
        }
        attempt++;
        if (attempt >= retries) throw err;
        const delay = 1000 * Math.pow(2, attempt);
        await new Promise(res => setTimeout(res, delay));
      }
    }
  }

  useEffect(() => {
    const handleOffline = () => {
      pauseRef.current = true;
      setIsPaused(true);
      setIsNetworkError(true);
      controllersRef.current.forEach(c => { try { c.abort(); } catch { /* ignore */ } });
      controllersRef.current = [];
    };
    const handleOnline = () => {
      setIsNetworkError(false);
      pauseRef.current = false;
      setIsPaused(false);
    };
    window.addEventListener("offline", handleOffline);
    window.addEventListener("online", handleOnline);
    return () => {
      window.removeEventListener("offline", handleOffline);
      window.removeEventListener("online", handleOnline);
    };
  }, []);

  const getStorageKey = (key: string) => `multipart-upload-${key}`;

  const cancelUpload = async () => {
    pauseRef.current = true;
    setIsPaused(false);
    setIsNetworkError(false);
    controllersRef.current.forEach(c => { try { c.abort(); } catch { /* ignore */ } });
    controllersRef.current = [];
    if (currentUploadRef.current) {
      try {
        await FileUploadAPI.abort(currentUploadRef.current.uploadId, currentUploadRef.current.key);
      } catch { /* ignore backend failure */ }
    }
    localStorage.removeItem(`multipart-upload-${currentUploadRef.current?.key}`);
    setProgress(0);
  };

  const retryUpload = () => {
    if (!uploadMutation.variables) return;
    uploadMutation.mutate(uploadMutation.variables);
  };

  const uploadMutation = useMutation<UploadResult | null, Error, UploadInput>({
    mutationFn: async ({ file, key, metadata }) => {
      const storageKey = getStorageKey(key);
      pauseRef.current = false;
      setIsPaused(false);
      setIsNetworkError(false);
      controllersRef.current = [];

      try{
        setProgress(0);

        let uploadId: string;
        let resolvedKey = key;
        let resolvedName: string | undefined;
        const originalName = file.name;

        const uploadedPartsMap = new Map<number, { ETag: string; ChecksumSHA256: string }>();
        const storedRaw = localStorage.getItem(storageKey);
        const stored: StoredUpload | null = storedRaw ? JSON.parse(storedRaw) : null;
        const isResumable = stored && stored.key === key && stored.uploadId;

        if (isResumable && stored) {
          uploadId = stored.uploadId;
          resolvedKey = stored.key;
          stored.uploadedParts.forEach(p => {
            uploadedPartsMap.set(p.PartNumber, { ETag: p.ETag, ChecksumSHA256: p.ChecksumSHA256 });
          });
          currentUploadRef.current = { uploadId, key: resolvedKey };
        } else {
          if (storedRaw) localStorage.removeItem(storageKey);
          const init = await FileUploadAPI.initiate(key, file.type, metadata);
          uploadId = init.uploadId;
          resolvedKey = init.key;
          resolvedName = init.resolvedName;
          currentUploadRef.current = { uploadId, key: resolvedKey };
          localStorage.setItem(storageKey, JSON.stringify({
            uploadId,
            key: resolvedKey,
            fileName: resolvedName ?? originalName,
            fileType: file.type,
            uploadedParts: [],
          }));
          if (resolvedName && resolvedName !== originalName) {
            toast.success(`"${originalName}" already exists — uploading as "${resolvedName}"`, {
              duration: 5000,
            });
          }
        }

        const chunks = createChunks(file);
        const partNumbers = chunks.map((_, i) => i + 1);

        const tasks = partNumbers.map((partNumber) => {
          return async () => {
            if (uploadedPartsMap.has(partNumber)) return;

            while (pauseRef.current) {
              await new Promise(r => requestAnimationFrame(r));
            }
            const chunk = chunks[partNumber - 1];
            const checksum = await generateChecksum(chunk);
            const { urls } = await FileUploadAPI.presign(uploadId, resolvedKey, [partNumber], checksum);
            const url = urls[0];
            const controller = new AbortController();
            controllersRef.current.push(controller);
            const resp = await fetch(url.url, {
              method: "PUT",
              headers: { "x-amz-checksum-sha256": checksum },
              body: chunk,
              signal: controller.signal,
            });

            controllersRef.current = controllersRef.current.filter(c => c !== controller);

            if (!resp.ok) {
              throw new Error("Upload failed");
            }

            const etag = resp.headers.get("etag");
            if (!etag) throw new Error("Missing ETag");
            uploadedPartsMap.set(partNumber, { ETag: etag, ChecksumSHA256: checksum });
            const partsArray = Array.from(uploadedPartsMap.entries()).map(([PartNumber, value]) => ({
              PartNumber,
              ETag: value.ETag,
              ChecksumSHA256: value.ChecksumSHA256,
            }));

            localStorage.setItem(storageKey, JSON.stringify({
              uploadId,
              key: resolvedKey,
              fileName: resolvedName ?? originalName,
              fileType: file.type,
              uploadedParts: partsArray,
            }));
            setProgress(Math.round((uploadedPartsMap.size / chunks.length) * 100));
          };
        });

        await runWithLimit(tasks, 50);

        if (pauseRef.current) throw new Error("Upload paused");

        if (uploadedPartsMap.size !== chunks.length) {
          setIsNetworkError(true);
          throw new Error("Upload incomplete. Some parts failed.");
        }

        const sortedParts = Array.from(uploadedPartsMap.entries())
          .map(([PartNumber, value]) => ({ PartNumber, ETag: value.ETag, ChecksumSHA256: value.ChecksumSHA256 }))
          .sort((a, b) => a.PartNumber - b.PartNumber);

        const result = await FileUploadAPI.complete({ uploadId, key: resolvedKey, parts: sortedParts });

        localStorage.removeItem(storageKey);
        setHasStoredUpload(false);
        setIsCompleted(true);

        return { ...result, resolvedName, originalName };
      } catch (error: unknown) {
        const err = error as { name?: string };
        if (err?.name === "AbortError") {
          return null;
        }
        if (!navigator.onLine) {
          pauseRef.current = true;
          setIsPaused(true);
          setIsNetworkError(true);
        }
        throw error;
      }
    },
    onSuccess: () =>  {
      queryClient.invalidateQueries({ queryKey: ['evidence'] });
      setProgress(0)
      setIsPaused(false)
      pauseRef.current = false
      toast.success('File Uploaded')
    },
    onError: (error) => {
      toast.error(error.message)
      pauseRef.current = true
      setIsPaused(true)
    }
  });

  return {
    uploadMutation,
    progress,
    pause,
    resume,
    cancelUpload,
    retryUpload,
    hasStoredUpload,
    isPaused,
    isNetworkError,
    isCompleted
  };
}
