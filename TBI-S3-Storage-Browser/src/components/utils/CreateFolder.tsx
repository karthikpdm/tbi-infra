import { Button } from "@aws-amplify/ui-react";
import { useState } from "react";
import {
  Dialog,
  DialogTitle,
  DialogContent,
  DialogActions,
  TextField,
} from "@mui/material";

import toast from "react-hot-toast";
import { useUser } from "../../context/UserContext";
import { useCreateFolder } from "../../hooks/useCreateFolder";
// resolveUniqueFilename import REMOVED — backend now handles dedup inside the create-folder endpoint

type CreateFolderProps = {
  basePath: string;
  onCreated: () => void;
  disabled?: boolean;
  onDuplicateError?: (message: string, type: 'error' | 'success') => void;
  folderExists?: (folderName: string) => boolean;
  refreshFiles?: () => Promise<void>;
  receivedTab?: boolean;
};

export const CreateFolder = ({
  basePath,
  onCreated,
  disabled,
  onDuplicateError,
  refreshFiles,
}: CreateFolderProps) => {
  const [open, setOpen] = useState(false);
  const [folderName, setFolderName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const { userInfo } = useUser();
  const { mutateAsync: createFolder } = useCreateFolder();

  const handleOpen = () => {
    setFolderName("");
    setError(null);
    setOpen(true);
  };

  const handleCreateFolder = async () => {
    setError(null);

    if (!folderName.trim()) {
      setError("Folder name is required");
      return;
    }

    if (folderName.includes("/")) {
      setError("Folder name cannot contain '/'");
      return;
    }

    try {
      setLoading(true);

      if (refreshFiles) {
        await refreshFiles();
      }

      const payload = {
        parent_path: basePath,
        folder_name: folderName.trim(),
        user_name: userInfo.user_name,
        user_role: userInfo.customRoles[0],
        email: userInfo.email,
      };

      const result = await createFolder(payload);

      if (result?.status === 200) {

        const resolvedName: string = result.data?.resolvedName ?? folderName.trim();
        const wasRenamed = resolvedName !== folderName.trim();

        if (wasRenamed) {
          toast(`"${folderName}" already exists — created as "${resolvedName}"`, {
            icon: 'ℹ️',
            duration: 5000,
          });
        } else {
          toast.success(result.data?.message ?? "Folder created");
        }

        onDuplicateError?.(`"${resolvedName}" created successfully`, "success");
        setOpen(false);
        onCreated();
      }
    } catch (err: any) {
      if (err.status === 401) {
        toast.error('Access Denied');
        setOpen(false);
        return;
      }
      setError("Failed to create folder");
    } finally {
      setLoading(false);
    }
  };

  return (
    <>
      <Button size="small" onClick={handleOpen} isDisabled={disabled}>
        New Folder
      </Button>
      <Dialog open={open} onClose={() => setOpen(false)} maxWidth="xs" fullWidth>
        <DialogTitle>Create Folder</DialogTitle>
        <DialogContent>
          <TextField
            autoFocus
            fullWidth
            margin="normal"
            label="Folder name"
            value={folderName}
            onChange={(e) => setFolderName(e.target.value)}
            onKeyDown={(e) => { if (e.key === 'Enter') handleCreateFolder(); }}
            helperText={error ?? "If the name already exists, a suffix will be added automatically"}
            error={!!error}
            disabled={loading}
          />
        </DialogContent>
        <DialogActions>
          <Button variation="link" onClick={() => setOpen(false)}>
            Cancel
          </Button>
          <Button
            variation="primary"
            onClick={handleCreateFolder}
            isDisabled={loading}
          >
            {loading ? "Creating..." : "Create"}
          </Button>
        </DialogActions>
      </Dialog>
    </>
  );
};