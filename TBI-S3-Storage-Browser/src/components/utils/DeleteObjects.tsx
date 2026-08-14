import { Button, Flex } from "@aws-amplify/ui-react";
import { useState } from "react";
import {
  Dialog,
  DialogTitle,
  DialogContent,
  DialogActions,
  Typography,
} from "@mui/material";
import { useQueryClient } from "@tanstack/react-query";
import { useDeleteEvidence } from "../../hooks/useDeleteEvidence";
import { CasesAPI } from "../../api/cases/cases.api";
import toast from "react-hot-toast";
const PROTECTED_FOLDER_NAMES = new Set(["Transcribe", "Translate"]);

type DeleteObjectsProps = {
  selectedPaths: string[];
  currentCaseNumber?: string | null;
  onDeleted: () => void;
  disabled?: boolean;
  selectedEvidenceItems?: {
    case_number: string;
    file_name_path: string;
    name?: string;
  }[];
  selectedCaseNumbers?: string[];
};

export const DeleteObjects = ({
  selectedPaths,
  currentCaseNumber,
  onDeleted,
  disabled,
  selectedEvidenceItems,
  selectedCaseNumbers,
}: DeleteObjectsProps) => {
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [errorOpen, setErrorOpen] = useState(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [isDeleting, setIsDeleting] = useState(false);
  const queryClient = useQueryClient();
  const { mutateAsync: deleteEvidence } = useDeleteEvidence();
  const selectedFolders = selectedPaths.filter(p => p.endsWith("/"));
  const hasFolders = selectedFolders.length > 0;
  const isRootCaseDeletion = !currentCaseNumber && (selectedCaseNumbers?.length ?? 0) > 0;

  const getNameFromPath = (fp: string): string => {
    const nodeIndex = fp.lastIndexOf("#NODE#");
    return nodeIndex !== -1 ? fp.slice(nodeIndex + 6) : fp;
  };

  const protectedItems = (selectedEvidenceItems ?? []).filter(item => {
    const name = item.name ?? getNameFromPath(item.file_name_path);
    return PROTECTED_FOLDER_NAMES.has(name);
  });

  const handleDeleteClick = () => {
    if (selectedPaths.length === 0 && !isRootCaseDeletion) return;

    if (protectedItems.length > 0) {
      const names = protectedItems
        .map(item => item.name ?? getNameFromPath(item.file_name_path))
        .join(", ");
      toast.error(
        `"${names}" ${protectedItems.length > 1 ? "are" : "is a"} system folder${protectedItems.length > 1 ? "s" : ""} and cannot be deleted.`
      );
      return;
    }

    setConfirmOpen(true);
  };

  const performDelete = async () => {
    try {
      setIsDeleting(true);

      if (isRootCaseDeletion && selectedCaseNumbers && selectedCaseNumbers.length > 0) {
        const result = await CasesAPI.softDelete(selectedCaseNumbers);
        if (result.failed && result.failed.length > 0) {
          toast.error(`${result.failed.length} case(s) failed to delete`);
        }
        queryClient.invalidateQueries({ queryKey: ["cases"] });

      } else if (currentCaseNumber && selectedEvidenceItems && selectedEvidenceItems.length > 0) {
        // Soft-delete evidence files/folders
        await deleteEvidence({ items: selectedEvidenceItems });
        queryClient.invalidateQueries({ queryKey: ['evidence'] });
      }

      onDeleted();
      setConfirmOpen(false);
    } catch {
      setErrorMsg("Failed to delete one or more items.");
      setErrorOpen(true);
    } finally {
      setIsDeleting(false);
      setConfirmOpen(false);
    }
  };

  const confirmMessage = () => {
    if (isRootCaseDeletion) {
      const count = selectedCaseNumbers!.length;
      return (
        <>
          <Typography gutterBottom>
            Move {count} case{count > 1 ? 's' : ''} to the recycle bin?
          </Typography>
          <Typography variant="body2" color="error">
            ⚠️ All evidence and folders inside the case{count > 1 ? 's' : ''} will also be moved to the recycle bin.
          </Typography>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
            Cases are permanently deleted after 30 days.
          </Typography>
        </>
      );
    }

    const count = selectedPaths.length;
    if (hasFolders) {
      const fileCount = count - selectedFolders.length;
      const folderLabel = `${selectedFolders.length} folder${selectedFolders.length > 1 ? 's' : ''}`;
      const fileLabel = fileCount > 0 ? ` and ${fileCount} file${fileCount > 1 ? 's' : ''}` : '';
      return (
        <>
          <Typography gutterBottom>
            Move {folderLabel}{fileLabel} to the recycle bin?
          </Typography>
          <Typography variant="body2" color="error">
            ⚠️ All contents inside the selected folder{selectedFolders.length > 1 ? 's' : ''} will also be moved to the recycle bin.
          </Typography>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
            Items are permanently deleted after 30 days.
          </Typography>
        </>
      );
    }
    return (
      <Typography>
        Move {count} item{count > 1 ? 's' : ''} to the recycle bin? Items will be permanently deleted after 30 days.
      </Typography>
    );
  };
  const isDisabled = disabled || (
    isRootCaseDeletion
      ? (selectedCaseNumbers?.length ?? 0) === 0
      : selectedPaths.length === 0
  );

  return (
    <>
      <Flex>
        <Button
          size="small"
          variation="destructive"
          isDisabled={isDisabled}
          onClick={handleDeleteClick}
        >
          Delete
        </Button>
      </Flex>

      {/* CONFIRM DIALOG */}
      <Dialog open={confirmOpen} onClose={() => setConfirmOpen(false)}>
        <DialogTitle>Move to Recycle Bin</DialogTitle>
        <DialogContent>{confirmMessage()}</DialogContent>
        <DialogActions>
          <Button variation="link" onClick={() => setConfirmOpen(false)}>
            Cancel
          </Button>
          <Button
            variation="destructive"
            onClick={performDelete}
            isLoading={isDeleting}
            loadingText="Deleting..."
          >
            Move to Recycle Bin
          </Button>
        </DialogActions>
      </Dialog>

      {/* ERROR DIALOG */}
      <Dialog open={errorOpen} onClose={() => setErrorOpen(false)}>
        <DialogTitle>Deletion error</DialogTitle>
        <DialogContent>
          <Typography>{errorMsg}</Typography>
        </DialogContent>
        <DialogActions>
          <Button variation="primary" onClick={() => setErrorOpen(false)}>
            Close
          </Button>
        </DialogActions>
      </Dialog>
    </>
  );
};
