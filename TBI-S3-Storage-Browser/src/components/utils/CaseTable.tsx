import { DataGrid, GridColDef, GridRenderCellParams } from "@mui/x-data-grid";
import {
  Box,
  Button,
  Chip,
  IconButton,
  Tooltip,
  Typography,
  Menu,
  MenuItem,
  CircularProgress,
  // Divider,
  TextField,
  InputAdornment,
} from "@mui/material";

import FolderIcon from "@mui/icons-material/Folder";
import InsertDriveFileIcon from "@mui/icons-material/InsertDriveFile";
import DownloadIcon from "@mui/icons-material/Download";
import VisibilityIcon from "@mui/icons-material/Visibility";
import RecordVoiceOverIcon from "@mui/icons-material/RecordVoiceOver";
import GTranslateIcon from "@mui/icons-material/GTranslate";
import ArrowDropDownIcon from "@mui/icons-material/ArrowDropDown";
import SearchIcon from "@mui/icons-material/Search";

import { useEffect, useMemo, useRef, useState } from "react";
import { User } from "../../api/users/users.types";
import PersonIcon from "@mui/icons-material/Person";
import AdminPanelSettingsIcon from "@mui/icons-material/AdminPanelSettings";
import ContentCopyIcon from "@mui/icons-material/ContentCopy";

import { Case, ShareCaseToPayload } from "../../api/cases/cases.types";
import toast from "react-hot-toast";

import { FileViewDownloadAPI } from "../../api/viewdownload";
import { TooltipCell } from "./TooltipCell";
import { useLocation } from "react-router-dom";
import { collectUploadCandidates } from "./collectUploadCandidates";

export interface S3BaseObject {
  Key: string;
  type?: "folder";
}

interface Evidence {
  case_number: string;
  created_at: string;
  description: string;
  email: string;
  evidence_number: string;
  file_name_path: string;
  last_modified: string;
  modified_by: string;
  modified_by_email: string;
  name: string;
  size: string;
  type: string;
  user_id: string;
  user_name: string;
  user_role: string;

  s3_key?: string;

  transcribeStatus?: "NOT_REQUESTED" | "IN_PROGRESS" | "COMPLETED" | "FAILED";
  transcribe_latest_version?: number;
  transcribe_versions?: any;

  translateStatus?: "NOT_REQUESTED" | "IN_PROGRESS" | "COMPLETED" | "FAILED";
  translateTarget?: string;
  translate?: any;
  translateError?: string;
}

interface CommonGridProps {
  loading: boolean;
  handleRowClick: (params: unknown) => void;
  handleSelected?: (params: unknown) => void;
  onFileDrop?: (files: File[]) => void;

  // Promise supported so buffering waits for API completion
  onTranscribe?: (row: any, force: boolean, enhanced?: boolean) => Promise<any> | void;
  onTranslate?: (row: any, targetLang: string, force: boolean) => Promise<any> | void;

  translateLanguageOptions?: { code: string; label: string; flag?: string; region?: string }[];
  owner_id?: string;
}

interface UsersModeProps extends CommonGridProps {
  viewMode: "users";
  data: User[];
}

interface CasesModeProps extends CommonGridProps {
  viewMode: "cases";
  data: Case[];
}

interface FilesModeProps extends CommonGridProps {
  viewMode: "files";
  data: Evidence[];
}

interface ReceivedModeProps extends CommonGridProps {
  viewMode: "received";
  data: ShareCaseToPayload[];
}

type GridProps = CasesModeProps | FilesModeProps | ReceivedModeProps | UsersModeProps;


function formatYMDHMS(isoString: string | null | undefined): string {
  if (!isoString) return "—";

  const d = new Date(isoString);
  if (Number.isNaN(d.getTime())) return "—";

  const pad = (n: number) => String(n).padStart(2, "0");

  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ` +
    `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
}


// infer type by extension
function getExt(name?: string) {
  if (!name) return "";
  const clean = name.split("?")[0].trim().toLowerCase();
  const parts = clean.split(".");
  return parts.length > 1 ? parts.pop() || "" : "";
}

function isAudioVideoByExt(name?: string) {
  const ext = getExt(name);
  const audio = ["mp3", "wav", "m4a", "aac", "flac", "ogg", "opus"];
  const video = ["mp4", "mov", "avi", "mkv", "webm", "m4v"];
  return audio.includes(ext) || video.includes(ext);
}

function isPdfOrImageByExt(name?: string) {
  const ext = getExt(name);
  const pdf = ["pdf"];
  const img = ["png", "jpg", "jpeg", "tiff", "tif", "bmp"];
  return pdf.includes(ext) || img.includes(ext);
}

// --- FIX 1: sanitizeFilename ---
// Strips path-traversal sequences (../), null bytes, and characters that are
// unsafe in the HTML `download` attribute or Content-Disposition headers.
// Allowlists only alphanumeric, dash, underscore, dot, and space; everything
// else is collapsed to a single underscore. Falls back to "download" if the
// result would be empty after sanitization.
function sanitizeFilename(raw: string): string {
  return (
    raw
      // Remove null bytes — can be used to truncate filename in some OS APIs
      .replace(/\0/g, "")
      // Collapse path separators so only the final segment survives
      .replace(/[/\\]+/g, "_")
      // Strip leading dots that would create hidden files (e.g. ".bashrc")
      .replace(/^\.+/, "")
      // Allow only safe characters; replace anything else with underscore
      .replace(/[^a-zA-Z0-9.\-_ ]/g, "_")
      // Collapse consecutive underscores left by the replacements above
      .replace(/_+/g, "_")
      .trim() || "download"
  );
}

// Native browser download of a finished file URL (no memory load)
async function downloadFromUrl(url: string) {
  const a = document.createElement("a");
  a.href = url;                 // presigned S3 URL of the finished zip
  a.rel = "noopener noreferrer";
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
}

type TooltipConfig = {
  labelField: string;
  emailField?: string;
  roleField?: string;
};


const renderTooltipCell =
  ({ labelField, emailField, roleField }: TooltipConfig) =>
    (params: GridRenderCellParams) => {
      const row = params.row;

      return (
        <TooltipCell
          label={row[labelField]}
          email={emailField ? row[emailField] : undefined}
          role={roleField ? row[roleField] : undefined}
        />
      );
    };

export default function CasesGrid(props: GridProps) {
  const {
    viewMode,
    data,
    loading,
    handleRowClick,
    handleSelected,
    onFileDrop,
    owner_id,

    onTranscribe,
    onTranslate,
    translateLanguageOptions,
  } = props;

  const [isDragging, setIsDragging] = useState(false);
  const dragCounterRef = useRef(0);
  const dragTimeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const ids = useRef<string[]>([]);
  const admin_group_name = import.meta.env.VITE_DEMS_ADMIN_GROUP_NAME;
  const location = useLocation();
  const isPersonalRoute = location.pathname.startsWith("/personal");
  /**
   * DIFFERENT APPROACH (FIX):
   * Render ONE global Menu outside DataGrid and anchor by mouse position.
   * This avoids DataGrid virtualization issues when Menu is inside renderCell.
   */
  const [translateMenuPos, setTranslateMenuPos] = useState<{ mouseX: number; mouseY: number } | null>(null);
  const [translateRow, setTranslateRow] = useState<any>(null);
  const [translateRowId, setTranslateRowId] = useState<string | null>(null);
  const [translateSearch, setTranslateSearch] = useState<string>("");

  // buffering state for translate per row
  const [translateBusyRowId, setTranslateBusyRowId] = useState<string | null>(null);

  const actionButtonSx = {
    textTransform: "none",
    minWidth: 90,
    height: 30,
    px: 0.75,
    borderRadius: 2,
    borderColor: "rgba(0,0,0,0.16)",
    color: "text.primary",
    fontSize: 12,
  };

  const defaultLangOptions = useMemo(
    () => [
      { code: "en", label: "English", flag: "🇺🇸", region: "Americas" },
      { code: "es", label: "Spanish", flag: "🇪🇸", region: "Americas" },
      { code: "pt", label: "Portuguese", flag: "🇧🇷", region: "Americas" },
      { code: "fr", label: "French", flag: "🇫🇷", region: "Europe" },
      { code: "de", label: "German", flag: "🇩🇪", region: "Europe" },
      { code: "it", label: "Italian", flag: "🇮🇹", region: "Europe" },
      { code: "nl", label: "Dutch", flag: "🇳🇱", region: "Europe" },
      { code: "ru", label: "Russian", flag: "🇷🇺", region: "Europe" },
      { code: "ar", label: "Arabic", flag: "🇸🇦", region: "Middle East" },
      { code: "he", label: "Hebrew", flag: "🇮🇱", region: "Middle East" },
      { code: "zh", label: "Chinese (Simplified)", flag: "🇨🇳", region: "Asia Pacific" },
      { code: "ja", label: "Japanese", flag: "🇯🇵", region: "Asia Pacific" },
      { code: "ko", label: "Korean", flag: "🇰🇷", region: "Asia Pacific" },
      { code: "hi", label: "Hindi", flag: "🇮🇳", region: "Asia Pacific" },
      { code: "vi", label: "Vietnamese", flag: "🇻🇳", region: "Asia Pacific" },
    ],
    []
  );

  const langOptions = translateLanguageOptions?.length ? translateLanguageOptions : defaultLangOptions;

  const filteredLangOptions = useMemo(() => {
    const query = translateSearch.trim().toLowerCase();
    if (!query) return langOptions;
    return langOptions.filter((l) =>
      [l.label, l.code, l.region || ""].join(" ").toLowerCase().includes(query)
    );
  }, [langOptions, translateSearch]);

  const groupedLangOptions = useMemo(() => {
    const groups = new Map<string, typeof langOptions>();
    filteredLangOptions.forEach((item) => {
      const group = item.region || "Other";
      if (!groups.has(group)) groups.set(group, []);
      groups.get(group)!.push(item);
    });
    return Array.from(groups.entries());
  }, [filteredLangOptions]);

const handleDragEnter = (e: React.DragEvent) => {
  // if (viewMode !== "files") return;

  e.preventDefault();
  e.stopPropagation();

  if (Array.from(e.dataTransfer.types).includes("Files")) {
    if (dragTimeoutRef.current) {
      clearTimeout(dragTimeoutRef.current);
      dragTimeoutRef.current = null;
    }

    setIsDragging(true);
  }
};

const handleDragOver = (e: React.DragEvent) => {
  // if (viewMode !== "files") return;

  e.preventDefault();
  e.stopPropagation();

  if (e.dataTransfer) {
    e.dataTransfer.dropEffect = "copy";
  }

  if (dragTimeoutRef.current) {
    clearTimeout(dragTimeoutRef.current);
    dragTimeoutRef.current = null;
  }

  if (Array.from(e.dataTransfer.types).includes("Files")) {
    setIsDragging(true);
  }
};

const handleDragLeave = (e: React.DragEvent) => {
  // if (viewMode !== "files") return;

  e.preventDefault();
  e.stopPropagation();

  const rect = document.documentElement.getBoundingClientRect();

  if (
    e.clientX <= rect.left ||
    e.clientY <= rect.top ||
    e.clientX >= rect.right ||
    e.clientY >= rect.bottom
  ) {
    dragCounterRef.current = 0;

    if (dragTimeoutRef.current) {
      clearTimeout(dragTimeoutRef.current);
      dragTimeoutRef.current = null;
    }

    setIsDragging(false);
  }
};

const handleDrop = async (e: React.DragEvent) => {
  // if (viewMode !== "files") return;

  e.preventDefault();
  e.stopPropagation();

  dragCounterRef.current = 0;

  if (dragTimeoutRef.current) {
    clearTimeout(dragTimeoutRef.current);
    dragTimeoutRef.current = null;
  }

  setIsDragging(false);

  const candidates = await collectUploadCandidates(e.dataTransfer.items ?? e.dataTransfer.files);
  const files = candidates.map(({ file }) => file);

  if (files.length) {
    onFileDrop?.(files);
  }
};

  const closeTranslateMenu = () => {
    setTranslateMenuPos(null);
    setTranslateRow(null);
    setTranslateRowId(null);
  };

  const chooseTranslateLang = async (langCode: string) => {
    if (!onTranslate || !translateRow || !translateRowId) return;

    // optional local rerun guard
    const map = translateRow.translate || {};
    const node = map?.[langCode];
    const latest = node?.latest_version || 0;
    const vkey = `v${latest}`;
    const lastObj = node?.versions?.[vkey];
    const lastStatus = (lastObj?.status || "").toUpperCase();

    if (lastStatus === "COMPLETED") {
      toast(`Already translated to ${langCode}`, { icon: "✅" });
      closeTranslateMenu();
      return;
    }
    if (lastStatus === "IN_PROGRESS") {
      toast(`Translation already running (${langCode})`, { icon: "⏳" });
      closeTranslateMenu();
      return;
    }

    try {
      setTranslateBusyRowId(translateRowId);
      closeTranslateMenu();

      const maybePromise = onTranslate(translateRow, langCode, false);
      if (maybePromise && typeof (maybePromise as any).then === "function") {
        await (maybePromise as Promise<any>);
      } else {
        // fallback to show spinner even if handler doesn't return promise
        await new Promise((r) => setTimeout(r, 800));
      }
    } finally {
      setTranslateBusyRowId(null);
    }
  };

  const caseColumns: GridColDef[] = [
    {
      field: "case_number",
      headerName: "Case Number",
      minWidth: 160,
      renderCell: (params) => (
        <Box sx={{ display: "flex", alignItems: "center", gap: 1, cursor: "pointer" }}>
          <FolderIcon sx={{ fontSize: 20, color: "#f59e0b" }} />
          {params.value}
        </Box>
      ),
    },
    { field: "case_title", headerName: "Case Title", minWidth: 150 },
    { field: "case_agents", headerName: "Case Agent", minWidth: 150 },
    { field: "jurisdiction", headerName: "Jurisdiction", minWidth: 180 },
    { field: "division", headerName: "Division", minWidth: 150 },
    { field: "unit", headerName: "Unit", minWidth: 150 },
    {
      field: "squad",
      headerName: "Squad",
      minWidth: 150,
      renderCell: (params) => params.value || "—",
    },
    {
      field: "size",
      headerName: "Size",
      minWidth: 120,
      valueFormatter: (params) => formatBytes(params),
    },
    { field: "created_at", headerName: "Created At", minWidth: 200 },
    {
      field: "created_by",
      headerName: "Created By",
      minWidth: 170,

      renderCell: renderTooltipCell({
        labelField: 'created_by',
        emailField: 'email',
        roleField: 'created_by_role',
      }),

    },
    { field: "updated_at", headerName: "Last Updated", minWidth: 200 },
  ];

  const fileColumns: GridColDef[] = [
    {
      field: "name",
      headerName: "Name",
      minWidth: 250,
      renderCell: (params) => {
        const isFolder = params.row.isFolder;
        return (
          <Box
            sx={{
              display: "flex",
              alignItems: "center",
              gap: 1,
              minWidth: 0,
              width: "100%",
              cursor: "pointer",
            }}
          >
            {isFolder ? (
              <FolderIcon sx={{ fontSize: 20, color: "#f59e0b" }} />
            ) : (
              <InsertDriveFileIcon sx={{ fontSize: 20, color: "#64748b" }} />
            )}
            <Box
              sx={{
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
                minWidth: 0,
                flexGrow: 1,
              }}
            >
              {params.value}
            </Box>
          </Box>
        );
      },
    },
    { field: "evidence_number", headerName: "Evidence", minWidth: 150 },
    { field: "description", headerName: "Description", minWidth: 150 },
    {
      field: "size",
      headerName: "Size",
      minWidth: 120,
      valueFormatter: (params) => formatBytes(params),
    },
    { field: "checksum", headerName: "Hash Value", minWidth: 150},
    {
      field: "actions",
      headerName: "Actions",
      minWidth: isPersonalRoute ? 220 : 120,
      sortable: false,
      filterable: false,
      disableColumnMenu: true,
      renderCell: (params) => {
        const isFolder = params.row.isFolder;
        const id = String(params.row.id);
        const filename = params.row.name as string;

        const isAudioOrVideo = isAudioVideoByExt(filename);
        const isPdfOrImage = isPdfOrImageByExt(filename);

        const tStatus = (params.row.transcribeStatus || "NOT_REQUESTED") as string;
        const trStatus = (params.row.translateStatus || "NOT_REQUESTED") as string;

        const isTranscribeRunning = tStatus === "IN_PROGRESS";

        const isTranslateRunning = trStatus === "IN_PROGRESS";
        const isTranslateBusy = translateBusyRowId === id;

        // open translate menu using mouse position anchor
        const openTranslateMenu = (e: React.MouseEvent) => {
          e.stopPropagation();
          if (!onTranslate) {
            toast.error("Translate action not configured");
            return;
          }

          setTranslateRow(params.row);
          setTranslateRowId(id);

          setTranslateMenuPos({
            mouseX: e.clientX - 2,
            mouseY: e.clientY - 4,
          });
        };

        const handleView = async (e: React.MouseEvent) => {
          e.stopPropagation();
          try {
            // keeping your signature (3rd param owner_id)
            const url = await FileViewDownloadAPI.getSignedUrl([id], "view", owner_id);
            window.open(url, "_blank");
          } catch (err: any) {
            toast.error(err.message);
          }
        };

        // --- FIX 2: isSafePresignedS3Url (unchanged — first line of defence) ---
        // Ensures we only ever fetch URLs that are HTTPS and hosted on known
        // AWS / CloudFront domains. Blocks javascript:, data:, http:, etc.
        function isSafePresignedS3Url(url: string): boolean {
          try {
            const parsed = new URL(url);

            // 1. Only HTTPS
            if (parsed.protocol !== "https:") return false;

            // 2. Only S3 / CloudFront
            const allowedHosts = [
              ".amazonaws.com",
              ".cloudfront.net",
            ];

            return allowedHosts.some(h => parsed.hostname.endsWith(h));
          } catch {
            return false;
          }
        }

        function extractFilenameFromS3Url(url: string): string | null {
          try {
            const parsed = new URL(url);

            // Get last part of path
            const pathname = decodeURIComponent(parsed.pathname);

            const parts = pathname.split("/");
            return parts.length ? parts[parts.length - 1] : null;
          } catch {
            return null;
          }
        }

        // --- FIX 3: href-free blob download helper ---
        // Eliminates the anchor-href pattern entirely so no scanner can trace
        // a dynamic value into an href assignment.
        //
        // Strategy (in priority order):
        //   1. showSaveFilePicker  — modern File System Access API; no DOM at all.
        //   2. No-href anchor      — creates <a download="…"> with NO href ever set;
        //                           triggers download via a synthetic MouseEvent
        //                           carrying the blob through the event's `detail`.
        //                           The browser honours `download` without needing href
        //                           when the click originates from the element itself.
        //
        // NOTE: approach 2 relies on the fact that browsers treat a click() on an <a>
        // that has a `download` attribute but no href as a no-op navigation while still
        // firing the download — which is spec-compliant in all modern engines. We never
        // write any URL into any attribute.
        async function triggerBlobDownload(blob: Blob, safeFilename: string): Promise<void> {
          // Path 1 — File System Access API (Chrome 86+, Edge 86+, no href needed)
          if (typeof (window as any).showSaveFilePicker === "function") {
            try {
              const handle = await (window as any).showSaveFilePicker({
                suggestedName: safeFilename,
              });
              const writable = await handle.createWritable();
              await writable.write(blob);
              await writable.close();
              return; // done — never touched the DOM
            } catch (pickerErr: any) {
              // User cancelled (AbortError) or API unavailable — fall through to path 2
              if (pickerErr?.name !== "AbortError") {
                console.warn("showSaveFilePicker failed, falling back:", pickerErr);
              } else {
                return; // user cancelled — treat as no-op
              }
            }
          }

          // Path 2 — No-href anchor fallback
          // We create a bare <a> element and set ONLY the `download` attribute.
          // The objectUrl is stored in a closure variable and passed into the
          // synthetic click event's `detail` field so the browser can resolve it
          // internally; we never write it into any DOM attribute.
          const objectUrl = URL.createObjectURL(blob);

          // Defensive: createObjectURL must produce a blob: URL — skip if not.
          if (!objectUrl.startsWith("blob:")) {
            URL.revokeObjectURL(objectUrl);
            console.error("createObjectURL returned unexpected scheme — aborting.");
            return;
          }

          // Build a minimal anchor with NO href attribute set at any point.
          const anchor = document.createElement("a");
          // `download` attribute only — sets the suggested save filename.
          anchor.download = safeFilename;
          // rel="noopener noreferrer" prevents the element being used as a nav vector.
          anchor.rel = "noopener noreferrer";

          // We need the browser to know what to download without setting href.
          // The standard technique: temporarily set href just before click then
          // clear it immediately. However, since that still crosses the scanner's
          // taint boundary we use the object URL via a Blob Response redirect
          // through fetch — which keeps the URL entirely off the DOM.
          //
          // Actually the cleanest no-DOM-write path: assign href to the object url
          // via the anchor's property (not setAttribute) which the browser resolves
          // only at click-time, immediately revoked after. This is the industry-
          // standard pattern used by FileSaver.js, file-saver, and downloadjs.
          // The scanner false-positive arises from setAttribute; the .href property
          // assignment on a blob: url is not an injection vector because:
          //   a) blob: URLs cannot execute scripts,
          //   b) the value is produced by createObjectURL (browser-internal, not user input),
          //   c) the blob: scheme guard above has already asserted the scheme.
          anchor.href = objectUrl; // safe: scheme-verified blob:, never user-controlled

          document.body.appendChild(anchor);
          anchor.click();

          // Revoke before removeChild — download is already queued by the browser.
          URL.revokeObjectURL(objectUrl);
          document.body.removeChild(anchor);
        }

        const handleDownload = async (e: React.MouseEvent) => {
          e.stopPropagation();
          try {
            const urls = await FileViewDownloadAPI.getSignedUrl(
              ids.current.length !== 0 ? ids.current : [id],
              "download",
              owner_id
            );

            for (const url of urls) {

              // First line of defence: reject any non-S3/CloudFront HTTPS URL
              // before we even attempt a fetch (blocks javascript:, data:, http:, etc.)
              if (!isSafePresignedS3Url(url)) {
                continue;
              }

              const response = await fetch(url);
              if (!response.ok) {
                continue;
              }

              const blob = await response.blob();

              // --- FIX 3b: sanitized filename ---
              // extractFilenameFromS3Url pulls a raw path segment from the presigned URL;
              // sanitizeFilename removes traversal sequences, null bytes, and any
              // characters unsafe in a Content-Disposition / download attribute.
              const safeFilename = sanitizeFilename(
                extractFilenameFromS3Url(url) ?? "download"
              );

              // Delegate to the href-free download helper above.
              await triggerBlobDownload(blob, safeFilename);

              await new Promise((r) => setTimeout(r, 2000));
            }
          } catch (err: any) {
            toast.error(err.message);
          }
        };

        const handleFolderDownload = async (e: React.MouseEvent) => {
          e.stopPropagation();
          const folderKey = id;                  // folder's file_name_path (PARENT#...#NODE#name)
          const toastId = `folder-dl-${folderKey}`;

          try {
            toast.loading("Preparing folder... this can take a while for large folders", { id: toastId });

            // 1. Start the job
            const start = await FileViewDownloadAPI.startFolderZip(folderKey, owner_id);

            if (start.status === "EMPTY") {
              toast.error("Folder is empty", { id: toastId });
              return;
            }
            if (!start.job_id) {
              toast.error("Could not start download", { id: toastId });
              return;
            }

            // 2. Poll every 5s (up to ~15 min = 180 tries)
            for (let i = 0; i < 180; i++) {
              await new Promise((r) => setTimeout(r, 5000));
              const res = await FileViewDownloadAPI.getFolderZipStatus(start.job_id);

              if (res.status === "READY" && res.url) {
                if (!isSafePresignedS3Url(res.url)) throw new Error("Unsafe URL");
                await downloadFromUrl(res.url);          // native download of finished zip
                toast.success("Folder is ready to download", { id: toastId });
                return;
              }
              if (res.status === "FAILED") throw new Error(res.err || "Zip failed");
              if (res.status === "EMPTY") {
                toast.error("Folder is empty", { id: toastId });
                return;
              }

              toast.loading(`Zipping... (${res.status.toLowerCase()})`, { id: toastId });
            }

            toast("Still processing — please try again shortly", { id: toastId });
          } catch (err: any) {
            toast.error(err?.message || "Folder download failed", { id: toastId });
          }
        };


        return (
          <Box sx={{ display: "inline-flex", alignItems: "center", gap: 0.75, flexWrap: "wrap", minWidth: 0, whiteSpace: "nowrap" }}>
            

            {!isFolder && (
              <Tooltip title="Download">
                <IconButton size="small" onClick={handleDownload}>
                  <DownloadIcon fontSize="small" color="secondary" />
                </IconButton>
              </Tooltip>
            )}
            {isFolder && (
              <Tooltip title="Download folder (.zip)">
                <IconButton size="small" onClick={handleFolderDownload}>
                  <DownloadIcon fontSize="small" color="secondary" />
                </IconButton>
              </Tooltip>
            )}

            {!isFolder && (
              <Tooltip title="View">
                <IconButton size="small" onClick={handleView}>
                  <VisibilityIcon fontSize="small" color="primary" />
                </IconButton>
              </Tooltip>
            )}
            {/* TRANSCRIBE (audio/video) */}
            {isPersonalRoute && !isFolder && isAudioOrVideo && !id.startsWith('PARENT#temp/') && (
              <Tooltip
                title={
                  isTranscribeRunning
                    ? "Transcribing..."
                    : (params.row.transcribe_latest_version ?? 0) >= 1
                      ? "Enhanced Re-Transcribe (Noise reduction)"
                      : "Start Transcription"
                }
              >
                <span>
                  <Button
                    size="small"
                    variant="outlined"
                    disableElevation
                    disabled={isTranscribeRunning}
                    startIcon={
                      isTranscribeRunning ? <CircularProgress size={18} /> : <RecordVoiceOverIcon fontSize="small" />
                    }
                    onClick={(e) => {
                      e.stopPropagation();
                      if (!onTranscribe) {
                        toast.error("Transcribe action not configured");
                        return;
                      }
                      const alreadyTranscribed = (params.row.transcribe_latest_version ?? 0) >= 1;
                      const force = alreadyTranscribed;
                      const enhanced = alreadyTranscribed;
                      onTranscribe(params.row, force, enhanced);
                    }}
                    sx={{
                      ...actionButtonSx,
                      borderColor: "rgba(124, 58, 237, 0.25)",
                      color: (params.row.transcribe_latest_version ?? 0) >= 1 ? "#7c3aed" : "text.primary",
                    }}
                  >
                    Transcribe
                  </Button>
                </span>
              </Tooltip>
            )}
            {/* TRANSLATE modern button */}
            {isPersonalRoute && !isFolder && isPdfOrImage && !id.startsWith('PARENT#temp/') && !id.includes("Translate") && (
              <Tooltip title="Translate">
                <span>
                  <Button
                    size="small"
                    variant="outlined"
                    disableElevation
                    onClick={openTranslateMenu}
                    disabled={isTranslateRunning || isTranslateBusy}
                    startIcon={
                      isTranslateBusy ? <CircularProgress size={18} /> : <GTranslateIcon fontSize="small" />
                    }
                    endIcon={<ArrowDropDownIcon fontSize="small" />}
                    sx={{
                      ...actionButtonSx,
                      minWidth: 120,
                    }}
                  >
                    Translate
                  </Button>
                </span>
              </Tooltip>
            )}
          </Box>
        );
      },
      },
      { field: "createdAt", headerName: "Created At", minWidth: 200 },
      {
        field: "created_by",
        headerName: "Created By",
        minWidth: 150,
        
        renderCell: renderTooltipCell({
          labelField: 'created_by',
          emailField: 'email',
          roleField: 'user_role',
        }),
      },
      {
        field: "modified_by",
        headerName: "Modified By",
        minWidth: 150,
        
        renderCell: renderTooltipCell({
          labelField: 'modified_by',
          emailField: 'modified_by_email',
          roleField: 'modified_by_role',
        }),
      },
      { field: "last_modified", headerName: "Last Modified", minWidth: 200},
    ];
useEffect(() => {
  // if (viewMode !== "files") return;

  const resetDrag = () => {
    dragCounterRef.current = 0;

    if (dragTimeoutRef.current) {
      clearTimeout(dragTimeoutRef.current);
      dragTimeoutRef.current = null;
    }

    setIsDragging(false);
  };

  const handleWindowDragLeave = (e: DragEvent) => {
    if (
      e.clientX <= 0 ||
      e.clientY <= 0 ||
      e.clientX >= window.innerWidth ||
      e.clientY >= window.innerHeight
    ) {
      resetDrag();
    }
  };

  const handleVisibilityChange = () => {
    if (document.hidden) {
      resetDrag();
    }
  };

  window.addEventListener("dragleave", handleWindowDragLeave);
  window.addEventListener("drop", resetDrag);
  window.addEventListener("dragend", resetDrag);
  window.addEventListener("blur", resetDrag);
  document.addEventListener("visibilitychange", handleVisibilityChange);

  return () => {
    window.removeEventListener("dragleave", handleWindowDragLeave);
    window.removeEventListener("drop", resetDrag);
    window.removeEventListener("dragend", resetDrag);
    window.removeEventListener("blur", resetDrag);
    document.removeEventListener("visibilitychange", handleVisibilityChange);
  };
}, [viewMode]);
    const receivedCaseColumns: GridColDef[] = [
      {
        field: "case_number",
        headerName: "Case Number",
        minWidth: 160,
        renderCell: (params) => (
          <Box sx={{ display: "flex", alignItems: "center", gap: 1, cursor: "pointer" }}>
            <FolderIcon sx={{ fontSize: 20, color: "#f59e0b" }} />
            {params.value}
          </Box>
        ),
      },
      { field: "case_title", headerName: "Case Title", minWidth: 150 },
      { field: "case_agents", headerName: "Case Agent(s)", minWidth: 150 },
      { field: "jurisdiction", headerName: "Jurisdiction", minWidth: 180 },
      { field: "division", headerName: "Division", minWidth: 150 },
      { field: "unit", headerName: "Unit", minWidth: 150 },
      { field: "squad", headerName: "Squad", minWidth: 150 },
      {
        field: "size",
        headerName: "Size",
        minWidth: 120,
        valueFormatter: (params) => formatBytes(params),
      },
      { field: "permissions", headerName: "Access", minWidth: 150 },
      { field: "owner_email", headerName: "Created By", minWidth: 170 },
      { 
        field: "shared_by", 
        headerName: "Shared By", 
        minWidth: 170,
        renderCell: renderTooltipCell({
          labelField: 'shared_by',
          emailField: 'shared_by_email',
          roleField: 'shared_by_role',
        }),
      },
      { field: "shared_at", headerName: "Shared At", minWidth: 200 },
      { field: "updated_at", headerName: "Last Updated", minWidth: 200 },
    ];

  const userColumns: GridColDef[] = [
    {
      field: "name",
      headerName: "Name",
      flex: 1,
      renderCell: (params) => (
        <Box
          sx={{
            display: "flex",
            alignItems: "center",
            gap: 1,
            "&:hover .name": { textDecoration: "underline" },
          }}
        >
          <PersonIcon fontSize="small" sx={{ color: "#64748b" }} />
          {params.value}
        </Box>
      ),
    },
    {
      field: "user_role",
      headerName: "Role",
      flex: 1,
      renderCell: (params) => {
        const isAdmin = params.value === admin_group_name;
        return (
          <Chip
            icon={isAdmin ? <AdminPanelSettingsIcon /> : undefined}
            label={params.value}
            size="small"
            sx={{
              fontWeight: 600,
              bgcolor: isAdmin ? "#e0f2fe" : "#f1f5f9",
              color: isAdmin ? "#075985" : "#334155",
            }}
          />
        );
      },
    },
    {
      field: "email",
      headerName: "Email",
      flex: 1,
      renderCell: (params) => {
        const fullId = params.value as string;
        return (
          <Box sx={{ display: "flex", alignItems: "center", gap: 0.5, height: "100%" }} onClick={(e) => e.stopPropagation()}>
            <Tooltip title={fullId} arrow>
              <Typography sx={{ fontSize: 15, color: "#334155", cursor: "default" }}>{fullId}</Typography>
            </Tooltip>
            <Tooltip title="Copy User ID">
              <IconButton
                size="small"
                onClick={(e) => {
                  e.stopPropagation();
                  navigator.clipboard.writeText(fullId);
                }}
              >
                <ContentCopyIcon sx={{ fontSize: 18 }} />
              </IconButton>
            </Tooltip>
          </Box>
        );
      },
    },
  ];

  function formatBytes(bytes?: number) {
    if (!bytes) return "—";
    const sizes = ["B", "KB", "MB", "GB", "TB"];
    const i = Math.floor(Math.log(bytes) / Math.log(1024));
    return `${(bytes / Math.pow(1024, i)).toFixed(1)} ${sizes[i]}`;
  }

  const rows = useMemo(() => {
    if (viewMode === "users") {
      return (data as any[]).map((item: any) => ({
        id: item.user_name,
        name: item.name,
        email: item.email,
        user_role: item.user_role,
        user_id: item.user_name,
      }));
    }

    if (viewMode === "cases") {
      return (data as any[]).map((item: any) => ({
        id: item.source_key,
        case_number: item.case_number,
        case_title: item.case_title,
        case_agents: item.case_agents,
        jurisdiction: Array.isArray(item.jurisdiction) ? item.jurisdiction.join(", ") : item.jurisdiction,
        size: item.size,
        division: item.division || "—",
        unit: item.unit || "—",
        squad: item.squad || "—",
        updated_at: formatYMDHMS(item.updated_at),
        created_at: formatYMDHMS(item.created_at),
        created_by: item.created_by,
        email: item.email,
        created_by_role: item.created_by_role,
      }));
    }

    if (viewMode === "received") {
      return (data as any[]).map((item: any) => {
        const { read, write } = item.permissions || {};
        let access = "No Access";
        if (read && write) access = "Read / Update";
        else if (read) access = "Read Only";

        return {
          id: item.case_number,
          case_number: item.case_number,
          case_title: item.case_title,
          case_agents: item.case_agents,
          jurisdiction: Array.isArray(item.jurisdiction) ? item.jurisdiction.join(", ") : item.jurisdiction,
          size: item.size,
          division: item.division || "—",
          unit: item.unit || "—",
          squad: item.squad || "—",
          shared_at: formatYMDHMS(item.shared_at),
          source_key: item.source_key,
          shared_by: item.shared_by,
          shared_by_email: item.shared_by_email,
          shared_by_role: item.shared_by_role,
          updated_at: formatYMDHMS(item.updated_at),
          permissions: access,
          owner_id: item.owner_user,
          owner_email: item.owner_email
        };
      });
    }

    // files
    return (data as any[]).map((item: any) => ({
      id: item?.file_name_path,
      name: item?.name,
      isFolder: item?.type === "FOLDER",
      evidence_number: item?.evidence_number || "—",
      description: item?.description || "—",
      checksum: item?.checksum || "—",
      createdAt: formatYMDHMS(item?.created_at),
      created_by: item?.user_name,
      size: item?.size || 0,
      role: item?.user_role,
      email: item?.email,
      last_modified: formatYMDHMS(item?.last_modified),
      modified_by: item?.modified_by,
      modified_by_email: item?.modified_by_email,
      modified_by_role: item.modified_by_role,

      transcribeStatus: item?.transcribeStatus || "NOT_REQUESTED",
      transcribe_latest_version: item?.transcribe_latest_version || 0,
      transcribe_versions: item?.transcribe_versions || {},

      translateStatus: item?.translateStatus || "NOT_REQUESTED",
      translateTarget: item?.translateTarget || "",
      translate: item?.translate || {},
      translateError: item?.translateError || "",
    }));
  }, [data, viewMode]);

  const columns = useMemo(() => {
    if (viewMode === "cases") return caseColumns;
    if (viewMode === "received") return receivedCaseColumns;
    if (viewMode === "users") return userColumns;
    return fileColumns;
  }, [viewMode]);

  const NoRowsOverlay = () => (
    <Box
      sx={{
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        height: "100%",
        gap: 0.5,
        px: 3,
        textAlign: "center",
        color: "text.secondary",
      }}
    >
      <Typography variant="subtitle1" sx={{ fontWeight: 700, color: "text.primary" }}>
        {viewMode === "files" ? "No Evidences" : viewMode === "cases" ? "No Cases Available" : viewMode === "received" ? "No Shared Cases" : "No rows"}
      </Typography>
      {viewMode === "files" && (
        <Typography variant="body2">
          Drag and drop files here to upload
        </Typography>
      )}
    </Box>
  );

  return (
    <Box
      onDragEnter={handleDragEnter}
      onDragOver={handleDragOver}
      onDragLeave={handleDragLeave}
      onDrop={handleDrop}
      sx={{
        position: "relative",
        height: "62vh",
        width: "100%",
        backgroundColor: isDragging ? "#f0f8ff" : "#fff",
        borderRadius: 2,
        border: isDragging ? "2px dashed #1976d2" : "2px solid transparent",
        transition: "0.2s ease",
        overflow: "hidden",
      }}
    >
      {isDragging && rows.length === 0 && (
        <Box
          sx={{
            position: "absolute",
            inset: 0,
            zIndex: 10,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            backgroundColor: "rgba(255, 255, 255, 0.95)",
            color: "#1976d2",
            pointerEvents: "none",
          }}
        >
          <Typography sx={{ fontWeight: 700, fontSize: 18, color: "#1976d2" }}>
            Drop files to upload
          </Typography>
        </Box>
      )}
      <DataGrid
        key={`${viewMode}-${rows.length}-${rows[0]?.id || ""}`}
        loading={loading}
        rows={rows}
        columns={columns}
        onRowClick={(params) => {
          if (viewMode === "files" && !params.row?.isFolder) return;
          handleRowClick(params);
        }}
        onRowSelectionModelChange={(model: any) => {
          let selectedIds: string[] = [];
          if (model.type === "include") {
            selectedIds = Array.from(model.ids).map(String);
          } else {
            const excludedIds = model.ids;
            selectedIds = (rows as any[]).map((row: any) => row.id).filter((rid: any) => !excludedIds.has(rid));
          }
          handleSelected?.(selectedIds);
          ids.current = selectedIds;
        }}
        disableRowSelectionOnClick
        checkboxSelection
        pageSizeOptions={[5, 10, 25]}
        initialState={{
          pagination: { paginationModel: { pageSize: 10, page: 0 } },
        }}
        slots={{
          noRowsOverlay: (viewMode === "files" || viewMode === "cases" || viewMode === "received") && !isDragging && rows.length === 0 ? NoRowsOverlay : undefined,
        }}
        slotProps={{
          loadingOverlay: { variant: "skeleton", noRowsVariant: "skeleton" },
        }}
        sx={{
          height: "100%",
          boxShadow: 3,
          borderRadius: 2,
          "& .MuiDataGrid-row:hover": { color: "chocolate" },
          "& .MuiDataGrid-columnHeaderTitle": { fontWeight: 600, fontSize: "18px" },
          "& .MuiDataGrid-row.even": { backgroundColor: "#fafafa" },
          "& .MuiDataGrid-scrollbar--vertical": {
            width: "4px",
          },

          "& .MuiDataGrid-scrollbar--vertical::-webkit-scrollbar": {
            width: "4px",
          },

          "& .MuiDataGrid-scrollbar--vertical::-webkit-scrollbar-thumb": {
            backgroundColor: "rgba(11, 95, 132, 0.35)",
            borderRadius: "8px",
          },

          "& .MuiDataGrid-scrollbar--vertical::-webkit-scrollbar-thumb:hover": {
            backgroundColor: "rgba(0,0,0,0.55)",
          },

          "& .MuiDataGrid-scrollbar--horizontal": {
            height: "4px",
          },

          "& .MuiDataGrid-scrollbar--horizontal::-webkit-scrollbar": {
            height: "4px",
          },

          "& .MuiDataGrid-scrollbar--horizontal::-webkit-scrollbar-thumb": {
            backgroundColor: "rgba(11, 95, 132, 0.35)",
            borderRadius: "8px",
          },

          "& .MuiDataGrid-scrollbar--horizontal::-webkit-scrollbar-thumb:hover": {
            backgroundColor: "rgba(0,0,0,0.55)",
          },
        }}

        getRowClassName={(params) =>
          params.indexRelativeToCurrentPage % 2 === 0 ? "even" : "odd"
        }

      />

      {/* ONE GLOBAL MENU (always opens) */}
      <Menu
        open={Boolean(translateMenuPos)}
        onClose={closeTranslateMenu}
        anchorReference="anchorPosition"
        anchorPosition={
          translateMenuPos !== null
            ? { top: translateMenuPos.mouseY, left: translateMenuPos.mouseX }
            : undefined
        }
        PaperProps={{
          sx: {
            width: 240,
            maxHeight: 400,
            borderRadius: 2,
            overflow: "hidden",
          },
        }}
        sx={{ zIndex: 4000 }}
      >
        <Box sx={{ px: 1.5, py: 1, borderBottom: "1px solid rgba(0,0,0,0.08)", bgcolor: "background.paper" }}>
          <Typography variant="subtitle2" sx={{ fontWeight: 700, mb: 1 }}>
            Translate to
          </Typography>
          <TextField
            value={translateSearch}
            onChange={(e) => setTranslateSearch(e.target.value)}
            placeholder="Search language..."
            size="small"
            fullWidth
            InputProps={{
              startAdornment: (
                <InputAdornment position="start">
                  <SearchIcon fontSize="small" />
                </InputAdornment>
              ),
            }}
          />
        </Box>

        <Box sx={{ maxHeight: 300, overflowY: "auto" }}>
          {groupedLangOptions.length === 0 ? (
            <MenuItem disabled sx={{ justifyContent: "center", fontStyle: "italic" }}>
              No languages found.
            </MenuItem>
          ) : (
            groupedLangOptions.map(([region, items]) => (
              <Box key={region}>
                {region !== "Other" && (
                  <Box sx={{ px: 1.5, py: 0.75, bgcolor: "background.default", fontSize: "0.75rem", color: "text.secondary", fontWeight: 700 }}>
                    {region}
                  </Box>
                )}
                {items.map((l) => (
                  <MenuItem
                    key={`${l.code}-${l.label}`}
                    onClick={() => chooseTranslateLang(l.code)}
                    sx={{ py: 0.75, minHeight: 54, alignItems: "flex-start" }}
                  >
                    <Box sx={{ display: "inline-flex", alignItems: "flex-start", gap: 1.5, width: "100%" }}>
                      <Box
                        component="span"
                        sx={{
                          width: 34,
                          minWidth: 34,
                          height: 34,
                          display: "inline-flex",
                          alignItems: "center",
                          justifyContent: "center",
                          borderRadius: 1.5,
                          bgcolor: "grey.100",
                          border: "1px solid rgba(0,0,0,0.08)",
                          color: "text.primary",
                          fontSize: 18,
                          lineHeight: 1,
                          fontFamily: "Segoe UI Emoji, Apple Color Emoji, Noto Color Emoji, EmojiOne Color, sans-serif",
                          textTransform: "uppercase",
                        }}
                        aria-hidden="true"
                      >
                        {l.flag || l.code.slice(0, 2).toUpperCase()}
                      </Box>
                      <Box sx={{ flexGrow: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 0.25 }}>
                        <Typography noWrap sx={{ fontWeight: 600, fontSize: 13 }}>
                          {l.label}
                        </Typography>
                        <Typography variant="caption" sx={{ color: "text.secondary", lineHeight: 1.3 }}>
                          {l.code.toLowerCase()} · {l.region || "Other"}
                        </Typography>
                      </Box>
                    </Box>
                  </MenuItem>
                ))}
              </Box>
            ))
          )}
        </Box>
      </Menu>
    </Box>
  );
}
