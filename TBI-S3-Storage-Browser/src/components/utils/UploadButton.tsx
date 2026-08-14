import { Button } from "@aws-amplify/ui-react";
import { useState, useEffect, useRef, DragEvent } from "react";
import { UploadDialog } from "./UploadDialog";
import { collectUploadCandidates } from "./collectUploadCandidates";

interface Case {
  case_number: string;
  case_title?: string;
}

type UploadButtonProps = {
  prefix: string; // MUST be full path ending with /
  onUploaded?: (uploadedName: string, originalName: string) => void;
  droppedFile?: File | File[] | null;
  onClearDroppedFile?: () => void;
  // resolveFilename REMOVED — duplicate resolution now happens in the backend /initiate call
  cases?: Case[];
};

export const UploadButton = ({
  prefix,
  onUploaded,
  droppedFile,
  onClearDroppedFile,
  cases,
}: UploadButtonProps) => {
  const [open, setOpen] = useState(false);
  const [localDroppedFiles, setLocalDroppedFiles] = useState<File[]>([]);
  const [isDragging, setIsDragging] = useState(false);
  const dragCounterRef = useRef(0);

  const getFilesFromValue = (value: File | File[] | null | undefined): File[] => {
    if (Array.isArray(value)) return value;
    return value ? [value] : [];
  };

  const initialFiles = getFilesFromValue(droppedFile).length > 0
    ? getFilesFromValue(droppedFile)
    : localDroppedFiles;

  useEffect(() => {
    if (initialFiles.length > 0) {
      setOpen(true);
    }
  }, [initialFiles]);

  const clearDroppedFile = () => {
    onClearDroppedFile?.();
    setLocalDroppedFiles([]);
  };

  const handleDragEnter = (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    dragCounterRef.current += 1;
    setIsDragging(true);
  };

  const handleDragOver = (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    if (e.dataTransfer) {
      e.dataTransfer.dropEffect = "copy";
    }
    setIsDragging(true);
  };

  const handleDragLeave = (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    dragCounterRef.current = Math.max(0, dragCounterRef.current - 1);
    if (dragCounterRef.current === 0) {
      setIsDragging(false);
    }
  };

  const handleDrop = async (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    dragCounterRef.current = 0;
    setIsDragging(false);

    const candidates = await collectUploadCandidates(e.dataTransfer?.items ?? e.dataTransfer?.files ?? null);
    if (!candidates.length) return;

    setLocalDroppedFiles(candidates.map(({ file }) => file));
  };

  return (
    <>
      <div
        onDragEnter={handleDragEnter}
        onDragOver={handleDragOver}
        onDragLeave={handleDragLeave}
        onDrop={handleDrop}
        style={{ display: "inline-flex", borderRadius: 6, background: isDragging ? "rgba(25, 118, 210, 0.08)" : undefined }}
      >
        <Button size="small" variation="primary" onClick={() => setOpen(true)}>
          {isDragging ? "Drop files or folders to upload" : "Upload"}
        </Button>
      </div>

      <UploadDialog
        open={open}
        onClose={() => {
          clearDroppedFile();
          setOpen(false);
        }}
        prefix={prefix}
        initialFiles={initialFiles}
        cases={cases}
        onUploaded={(uploadedName: string, originalName: string) => {
          onUploaded?.(uploadedName, originalName);
          clearDroppedFile();
          setOpen(false);
        }}
      />
    </>
  );
};