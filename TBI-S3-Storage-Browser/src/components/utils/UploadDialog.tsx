import {
  Dialog,
  DialogTitle,
  DialogContent,
  DialogActions,
  Button,
  TextField,
  Stack,
  LinearProgress,
  Typography,
  IconButton,
  Box,
  InputAdornment,
  MenuItem,
} from "@mui/material";
import { Pause, PlayArrow } from "@mui/icons-material";
import { useState, useEffect, useMemo, DragEvent, type ChangeEvent, type InputHTMLAttributes } from "react";
import { useFileUploader } from "../../hooks/useMultipartUpload";
import { useUploadManager } from '../../context/UploadContext'
import DisabledByDefaultIcon from '@mui/icons-material/DisabledByDefault';
import toast from "react-hot-toast";
import { collectUploadCandidates, createUploadCandidate } from "./collectUploadCandidates";

interface Case {
  case_number: string;
  case_title?: string;
}

type Props = {
  open: boolean;
  onClose: () => void;
  prefix: string;
  onUploaded?: (uploadedName: string, originalName: string) => void;
  initialFile?: File | null;
  initialFiles?: File[] | null;
  cases?: Case[];
};

type UploadFileItem = {
  file: File,
  relativePath: string,
  evidenceNumber: string,
  description: string,
  selected?: boolean
}

type FolderMetaItem = {
  path: string; // folder path relative to prefix, e.g. "myfolder/sub1"
  evidenceNumber: string;
  description: string;
};

type WizardStep =
  | { kind: 'folder'; index: number; label: string }
  | { kind: 'file'; index: number; label: string };

export function UploadDialog({
  open,
  onClose,
  prefix,
  onUploaded,
  initialFile,
  initialFiles,
  cases,
}: Props) {
  const [files, setFiles] = useState<UploadFileItem[]>([]);
  const [folderMeta, setFolderMeta] = useState<FolderMetaItem[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [selectedCase, setSelectedCase] = useState('');
  const isTemptab = location.pathname.includes("temp");
  const evidencePrefix = selectedCase ? `${selectedCase}-E` : (isTemptab ? '' : `${prefix.split('/')[2]}-E`);
  const [loading, setLoading] = useState(false);
  const [currentIndex, setCurrentIndex] = useState(0);
  const [stepMode, setStepMode] = useState(false);
  const [dragging, setDragging] = useState(false);
  const { addFiles } = useUploadManager();
  const {
    uploadMutation,
    progress,
    pause,
    resume,
    cancelUpload,
    retryUpload,
    isPaused,
    isNetworkError
  } = useFileUploader();

  useEffect(() => {
    if (!open) {
      setFiles([]);
      setFolderMeta([]);
      setError(null);
      setSelectedCase('');
      setStepMode(false);
      setCurrentIndex(0);
      return;
    }

    setSelectedCase(prefix.split('/')[1]);

    const seededFiles = initialFiles && initialFiles.length > 0
      ? initialFiles
      : initialFile
        ? [initialFile]
        : [];

    if (seededFiles.length > 0) {
      setFiles(seededFiles.map((file) => {
        const candidate = createUploadCandidate(file);
        return { file: candidate.file, relativePath: candidate.relativePath, evidenceNumber: "", description: "", selected: true };
      }));
      setCurrentIndex(0);
      setError(null);
      setStepMode(false);
    } else {
      setFiles([]);
      setError(null);
      setCurrentIndex(0);
      setStepMode(false);
    }
  }, [open, initialFile, initialFiles, prefix]);
  
  const directoryInputProps: InputHTMLAttributes<HTMLInputElement> & {
    webkitdirectory?: string;
    directory?: string;
    multiple?: boolean;
  } = {
    webkitdirectory: "true",
    directory: "true",
    multiple: true,
  };

  const handleFileInputChange = (e: ChangeEvent<HTMLInputElement>) => {
    const selected = e.target.files ? Array.from(e.target.files) : [];
    setFiles(selected.map((file) => {
      const candidate = createUploadCandidate(file);
      return { file: candidate.file, relativePath: candidate.relativePath, evidenceNumber: "", description: "", selected: true };
    }));
    setCurrentIndex(0);
    setError(null);
    e.target.value = "";
  };

  const folderPaths = useMemo(() => {
    const set = new Set<string>();
    files.forEach((item) => {
      const segments = item.relativePath.split('/').filter(Boolean);
      segments.pop(); // drop the file name itself
      for (let i = 0; i < segments.length; i++) {
        set.add(segments.slice(0, i + 1).join('/'));
      }
    });
    return Array.from(set).sort((a, b) => {
      const depthDiff = a.split('/').length - b.split('/').length;
      return depthDiff !== 0 ? depthDiff : a.localeCompare(b);
    });
  }, [files]);

  useEffect(() => {
    setFolderMeta((prev) => {
      const prevByPath = new Map(prev.map((f) => [f.path, f]));
      return folderPaths.map((path) => prevByPath.get(path) ?? { path, evidenceNumber: "", description: "" });
    });
  }, [folderPaths]);

  const wizardSteps: WizardStep[] = [
    ...folderMeta.map((f, index): WizardStep => ({ kind: 'folder', index, label: f.path })),
    ...files.map((f, index): WizardStep => ({ kind: 'file', index, label: f.relativePath || f.file.name })),
  ];

  const getStepMeta = (step: WizardStep | undefined) => {
    if (!step) return undefined;
    return step.kind === 'folder' ? folderMeta[step.index] : files[step.index];
  };

  const currentStep = wizardSteps[currentIndex];

  const validateSuffix = (value: string) => /^\d{5}$/.test(value);

  useEffect(() => {
    if (uploadMutation.isSuccess) {
      onUploaded?.('', '');
      onClose();
    }
  }, [uploadMutation.isSuccess]);

  const isStepValid = (step: WizardStep | undefined): boolean => {
    const item = getStepMeta(step);
    if (!item) return false;

    // description rules stay the same
    if (isTemptab && item.description.trim() === '') return false;

    if (item.evidenceNumber && !validateSuffix(item.evidenceNumber)) {
      return false;
    }

    return true;
  };

  const isCurrentValid = () => isStepValid(currentStep);
  const isAllValid = () => wizardSteps.every((s) => isStepValid(s));

  const handleDragEnter = (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    setDragging(true);
  };

  const handleDragOver = (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    setDragging(true);
  };

  const handleDragLeave = () => {
    setDragging(false);
  };

  const handleDrop = async (e: DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    setDragging(false);

    const candidates = await collectUploadCandidates(e.dataTransfer?.items ?? e.dataTransfer?.files ?? null);
    if (!candidates.length) return;

    setFiles(
      candidates.map(({ file, relativePath }) => ({
        file,
        relativePath,
        evidenceNumber: "",
        description: "",
        selected: true,
      }))
    );
    setCurrentIndex(0);
    setError(null);
  };

  const handleUpload = async () => {
    // const filesToUpload = files.filter((f) => f.selected !== false);
    
  const filesToUpload = files
      .filter(f => f.selected !== false)
      .map(f => {
        if (!f.evidenceNumber) {
          return {
            ...f,
            evidenceNumber: "",
          };
        }

        return {
          ...f,
          evidenceNumber: `${evidencePrefix}${f.evidenceNumber}`,
        };
      });

    if (!filesToUpload.length) {
      setError("Please select at least one file to upload.");
      return;
    }

    const folderMetadata: Record<string, { evidenceNumber: string; description: string }> = {};
    folderMeta.forEach((f) => {
      if (!f.evidenceNumber && !f.description) return;
      folderMetadata[f.path] = {
        evidenceNumber: f.evidenceNumber ? `${evidencePrefix}${f.evidenceNumber}` : "",
        description: f.description,
      };
    });

    setError(null);
    setLoading(true);

    try {
      addFiles(filesToUpload, prefix, folderMetadata);
      setLoading(false);
      setStepMode(false);

      const totalCount = filesToUpload.length;
      toast.success(totalCount === 1 ? `1 file upload in progress...` : `${totalCount} files upload in progress...`);

      const first = filesToUpload[0];
      onUploaded?.(first.file.name, first.file.name);
      onClose();
    } catch {
      setLoading(false);
      setError("Upload failed");
    }
  };

  const togglePause = () => { if (isPaused) resume(); else pause(); };

  const handleFieldChange = (field: "evidenceNumber" | "description", value: string) => {
    const step = currentStep;
    if (!step) return;

    if (step.kind === 'folder') {
      setFolderMeta((prev) => {
        const updated = [...prev];
        updated[step.index] = { ...updated[step.index], [field]: value };
        return updated;
      });
    } else {
      setFiles((prev) => {
        const updated = [...prev];
        updated[step.index] = { ...updated[step.index], [field]: value };
        return updated;
      });
    }
  };

  const removeFileAt = (idx: number) => {
    setFiles((prev) => {
      const next = prev.filter((_, i) => i !== idx);
      const newTotal = folderMeta.length + next.length;
      if (!isTemptab && stepMode && currentIndex >= newTotal) {
        setCurrentIndex(Math.max(0, newTotal - 1));
      }
      return next;
    });
  };

  const selectedCount = files.filter((f) => f.selected !== false).length;

  useEffect(() => {
    if (selectedCount === 0) setStepMode(false);
  }, [selectedCount]);

  return (
    <Dialog
      open={open}
      onClose={(reason) => {
        if (reason === 'backdropClick') return;
        setFiles([]);
        setError(null);
        setStepMode(false);
        onClose();
      }}
      maxWidth="sm"
      fullWidth
    >
      <DialogTitle sx={{ fontWeight: 600 }}>
        Upload Evidence
      </DialogTitle>

      <DialogContent>
        <Stack spacing={3} mt={1}>
          {!stepMode && files.length === 0 && (
            <Box
              onDragEnter={handleDragEnter}
              onDragOver={handleDragOver}
              onDragLeave={handleDragLeave}
              onDrop={handleDrop}
              sx={{
                p: 3,
                borderRadius: 2,
                border: dragging ? "2px dashed #1976d2" : "1px dashed rgba(0,0,0,0.12)",
                bgcolor: dragging ? "rgba(25,118,210,0.08)" : "transparent",
                textAlign: "center",
              }}
            >
              <Typography variant="body1" sx={{ mb: 2 }}>
                Drag and drop files or folders here, or click below to select.
              </Typography>
              <Stack direction="row" spacing={2} justifyContent="center">
                <Button variant="outlined" component="label" disabled={loading}>
                  Select Files
                  <input
                    type="file"
                    hidden
                    multiple
                    onChange={handleFileInputChange}
                  />
                </Button>
                <Button variant="outlined" component="label" disabled={loading}>
                  Select Folder
                  <input
                    {...directoryInputProps}
                    type="file"
                    hidden
                    onChange={handleFileInputChange}
                  />
                </Button>
              </Stack>
            </Box>
          )}
          {files.length > 0 && (
            <Box sx={{ fontFamily: "inherit", fontSize: 20 }}>
              Total files selected {files.length}
            </Box>
          )}

          {files.length > 0 && files.map((item, index) => (
            <Box
              key={item.file.name + index}
              sx={{
                fontFamily: "inherit",
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 1,
                border: "1px solid",
                borderColor: "divider",
                borderRadius: 1,
                px: 1.5,
                py: 1,
                minWidth: 20,
              }}
            >
              <Stack direction="row" alignItems="center" spacing={1} sx={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis' }}>
                <Box sx={{ flex: 1, minWidth: 0 }}>
                  <Typography fontWeight={300} noWrap title={item.relativePath || item.file.name}>
                    {item.relativePath || item.file.name}
                  </Typography>
                </Box>
              </Stack>
              <IconButton
                aria-label="remove-file"
                color="error"
                onClick={() => removeFileAt(index)}
                title="Remove from list"
                size="small"
                sx={{ borderColor: "divider" }}
              >
                <DisabledByDefaultIcon />
              </IconButton>
            </Box>
          ))}

          {folderMeta.length > 0 && (
            <Box sx={{ fontFamily: "inherit", fontSize: 13, color: "text.secondary" }}>
              {folderMeta.length} folder{folderMeta.length > 1 ? "s" : ""} will be created: {folderMeta.map((f) => f.path).join(", ")}
            </Box>
          )}

          {stepMode && wizardSteps.length > 0 && currentStep && (
            <Box>
              <Typography fontWeight={600}>
                {currentStep.kind === 'folder' ? 'Folder' : 'File'} {currentIndex + 1} of {wizardSteps.length}
              </Typography>
              <Typography variant="body2" color="text.secondary">
                {currentStep.label}
              </Typography>
              {isTemptab && cases && cases.length > 0 && (
                <TextField
                  select
                  label="Case"
                  value={selectedCase}
                  onChange={(e) => {
                    setSelectedCase(e.target.value);
                    setError('');
                  }}
                  fullWidth
                  sx={{ mt: 3 }}
                  helperText="Select a case to auto-prefix the evidence number"
                >
                  <MenuItem value="">— No case selected —</MenuItem>
                  {cases.map(c => (
                    <MenuItem key={c.case_number} value={c.case_number}>
                      {c.case_number}{c.case_title ? ` — ${c.case_title}` : ''}
                    </MenuItem>
                  ))}
                </TextField>
              )}
              <TextField
                required={isTemptab}
                disabled={isTemptab && !selectedCase}
                sx={{ mt: 3 }}
                label="Kaseware Evidence Number"
                placeholder={isTemptab ? "00001" : "00001 (Optional)"}
                slotProps={{
                  input: {
                    startAdornment: (
                      <InputAdornment sx={{ fontWeight: 600 }} position="start">
                        {evidencePrefix}
                      </InputAdornment>
                    ),
                  },
                }}
                value={getStepMeta(currentStep)?.evidenceNumber?.replace(`${evidencePrefix}`, "") ?? ""}
                onChange={(e) => {
                  handleFieldChange("evidenceNumber", e.target.value);
                }}
                error={
                  (getStepMeta(currentStep)?.evidenceNumber !== "" && !validateSuffix(getStepMeta(currentStep)?.evidenceNumber ?? ""))
                }

                    helperText={
                        getStepMeta(currentStep)?.evidenceNumber &&
                            !validateSuffix(getStepMeta(currentStep)?.evidenceNumber ?? "")
                              ? "Must be exactly 5 digits"
                              : "Leave empty to skip evidence metadata"
                      }

                fullWidth
              />

              <TextField
                required={isTemptab}
                sx={{ mt: 3 }}
                label="Description"
                placeholder={isTemptab ? "Required - describe this evidence..." : "Optional - describe this evidence..."}
                multiline
                rows={2}
                value={getStepMeta(currentStep)?.description ?? ""}
                onChange={(e) => handleFieldChange("description", e.target.value)}
                fullWidth
              />
            </Box>
          )}
          {uploadMutation.isPending && (
            <Box>
              <LinearProgress variant="determinate" value={progress} sx={{ height: 8, borderRadius: 5 }} />
              <Stack direction="row" justifyContent="space-between" alignItems="center" mt={1}>
                <Typography variant="caption">
                  {isNetworkError ? "Paused — Network disconnected" : isPaused ? "Paused" : `${progress}% uploaded`}
                </Typography>
                <IconButton
                  size="small"
                  disabled={isNetworkError && !navigator.onLine}
                  onClick={togglePause}
                  sx={{ border: "1px solid", borderColor: "divider" }}
                >
                  {isPaused ? <PlayArrow fontSize="small" /> : <Pause fontSize="small" />}
                </IconButton>
              </Stack>
            </Box>
          )}
          {uploadMutation.isError && (
            <Button variant="contained" color="warning" onClick={() => { setError(null); retryUpload(); }}>
              Retry
            </Button>
          )}

          {error && <Typography color="error">{error}</Typography>}
        </Stack>
      </DialogContent>

      <DialogActions sx={{ px: 3, pb: 2 }}>
        <Button
          onClick={async () => {
            await cancelUpload();
            setFiles([]);
            setStepMode(false);
            setError(null);
            onClose();
          }}
        >
          Cancel
        </Button>

        {files.length > 0 && !stepMode && (
          <>
            <Button onClick={() => handleUpload()}>
              Skip Metadata and Upload
            </Button>
            <Button
              variant="contained"
              onClick={() => setStepMode(true)}
              sx={{ borderRadius: 3 }}
            >
              Add Metadata and Upload
            </Button>
          </>
        )}
        {stepMode && currentIndex > 0 && (
          <Button onClick={() => setCurrentIndex((prev) => prev - 1)}>
            Previous
          </Button>
        )}
        {stepMode && currentIndex < wizardSteps.length - 1 && (
          <Button
            variant="contained"
            disabled={!isCurrentValid()}
            onClick={() => setCurrentIndex((prev) => prev + 1)}
          >
            Next
          </Button>
        )}

        {stepMode && currentIndex === wizardSteps.length - 1 && (
          <Button
            variant="contained"
            disabled={loading || !isAllValid()}
            onClick={handleUpload}
            sx={{ borderRadius: 3 }}
          >
            {loading ? 'Checking...' : 'Upload All'}
          </Button>
        )}
      </DialogActions>
    </Dialog>
  );
}
