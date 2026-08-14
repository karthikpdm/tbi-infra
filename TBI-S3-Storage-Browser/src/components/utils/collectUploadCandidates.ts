export type UploadCandidate = {
  file: File;
  relativePath: string;
};

export const normalizeRelativePath = (value: string) =>
  value.replace(/\\/g, "/").replace(/^\.\//, "").replace(/^\/+/, "");

export const buildUploadPath = (prefix: string, relativePath: string) => {
  const normalizedPrefix = prefix.endsWith("/") ? prefix : `${prefix}/`;
  const normalizedRelativePath = normalizeRelativePath(relativePath);
  return `${normalizedPrefix}${normalizedRelativePath}`;
};

const getWebkitRelativePath = (file: File) => {
  const raw = (file as File & { webkitRelativePath?: string }).webkitRelativePath;
  return raw ? normalizeRelativePath(raw) : file.name;
};

// Chrome's DirectoryReader only returns up to 100 entries per readEntries()
// call — it must be called repeatedly until it resolves empty to get the
// full listing, otherwise folders with 100+ files silently lose the rest.
const readAllDirectoryEntries = async (directory: FileSystemDirectoryEntry) => {
  const reader = directory.createReader();
  const all: FileSystemEntry[] = [];
  while (true) {
    const batch = await new Promise<FileSystemEntry[]>((resolve, reject) => {
      reader.readEntries(resolve, reject);
    });
    if (batch.length === 0) break;
    all.push(...batch);
  }
  return all;
};

// Stamp webkitRelativePath onto the File itself (not just the wrapper
// object) so the folder path survives even if a caller passes the bare
// File along without carrying the { file, relativePath } pair — e.g. drop
// handlers elsewhere in the app that only forward File[].
const withRelativePath = (file: File, relativePath: string) => {
  try {
    Object.defineProperty(file, "webkitRelativePath", {
      value: relativePath,
      configurable: true,
    });
  } catch {
    // Some environments may disallow redefining this — relativePath is
    // still returned alongside the file for callers that use it directly.
  }
  return file;
};

const collectFromEntry = async (
  entry: FileSystemEntry,
  basePath = ""
): Promise<UploadCandidate[]> => {
  const currentPath = basePath ? `${basePath}/${entry.name}` : entry.name;

  if (entry.isFile) {
    const fileEntry = entry as FileSystemFileEntry;
    const file = await new Promise<File>((resolve, reject) => {
      fileEntry.file(resolve, reject);
    });

    const relativePath = normalizeRelativePath(currentPath);
    return [{ file: withRelativePath(file, relativePath), relativePath }];
  }

  if (entry.isDirectory) {
    const entries = await readAllDirectoryEntries(entry as FileSystemDirectoryEntry);
    const nested = await Promise.all(entries.map((child) => collectFromEntry(child, currentPath)));
    return nested.flat();
  }

  return [];
};

export const createUploadCandidate = (file: File): UploadCandidate => ({
  file,
  relativePath: getWebkitRelativePath(file),
});

export const collectUploadCandidates = async (
  input: FileList | DataTransferItemList | FileSystemEntry[] | null | undefined
): Promise<UploadCandidate[]> => {
  if (!input) return [];

  if (typeof FileList !== "undefined" && input instanceof FileList) {
    return Array.from(input).map(createUploadCandidate);
  }

  if (typeof DataTransferItemList !== "undefined" && input instanceof DataTransferItemList) {
    const entries: FileSystemEntry[] = [];

    for (const item of Array.from(input)) {
      const entry = item.webkitGetAsEntry?.();
      if (entry) {
        entries.push(entry);
        continue;
      }

      const file = item.getAsFile();
      if (file) {
        entries.push({
          isFile: true,
          isDirectory: false,
          name: file.name,
          fullPath: file.name,
          filesystem: null,
          getParent: () => null,
          file: (cb: (file: File) => void) => cb(file),
        } as unknown as FileSystemEntry);
      }
    }

    const collected = await Promise.all(entries.map((entry) => collectFromEntry(entry)));
    return collected.flat();
  }

  if (Array.isArray(input)) {
    const collected = await Promise.all(input.map((entry) => collectFromEntry(entry)));
    return collected.flat();
  }

  return [];
};
