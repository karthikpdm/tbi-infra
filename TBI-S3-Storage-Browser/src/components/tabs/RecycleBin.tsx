import { useState } from 'react';
import {
  Dialog, DialogTitle, DialogContent, DialogActions,
  Typography, Chip, Tooltip, Tabs, Tab, Box,
} from '@mui/material';
import { DataGrid, GridColDef } from '@mui/x-data-grid';
import { Button } from '@aws-amplify/ui-react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { EvidenceAPI } from '../../api/evidence/evidence.api';
import { CasesAPI } from '../../api/cases/cases.api';
import { useRestoreEvidence } from '../../hooks/useDeleteEvidence';
import toast from 'react-hot-toast';
import FolderIcon from '@mui/icons-material/Folder';
import InsertDriveFileIcon from '@mui/icons-material/InsertDriveFile';

function daysLeft(deletedAt?: string): number {
  if (!deletedAt) return 30;
  return Math.max(0, 30 - Math.floor((Date.now() - new Date(deletedAt).getTime()) / 86_400_000));
}

function ExpiryChip({ value }: { value: number }) {
  return (
    <Chip
      label={`${value}d`}
      size="small"
      color={value <= 7 ? 'error' : value <= 14 ? 'warning' : 'default'}
    />
  );
}

function EvidenceTab() {
  const [selectedRows, setSelectedRows] = useState<string[]>([]);
  const [restoreOpen, setRestoreOpen] = useState(false);
  const [notRestorableItems, setNotRestorableItems] = useState<{ item: string; reason: string }[]>([]);
  const [resultOpen, setResultOpen] = useState(false);

  const { data: deletedItems, isLoading, refetch } = useQuery({
    queryKey: ['recycle-bin-evidence'],
    queryFn: () => EvidenceAPI.getDeletedEvidence(),
    refetchOnMount: 'always',
  });

  const { mutateAsync: restoreEvidence, isPending: restoring } = useRestoreEvidence();

  const rows = (deletedItems ?? []).map(item => ({
    id: item.file_name_path,
    name: item.name,
    isFolder: item.type === 'FOLDER',
    case_number: item.case_number,
    evidence_number: item.evidence_number || '—',
    description: item.description || '—',
    deleted_at: item.deleted_at ? new Date(item.deleted_at).toLocaleString() : '—',
    file_name_path: item.file_name_path,
    daysLeft: daysLeft(item.deleted_at),
  }));

  const columns: GridColDef[] = [
    {
      field: 'name', headerName: 'Name', flex: 1.5,
      renderCell: (params) => (
        <Box sx={{ display: 'flex', alignItems: 'center', gap: 1 }}>
          {params.row.isFolder
            ? <FolderIcon sx={{ fontSize: 18, color: '#f59e0b' }} />
            : <InsertDriveFileIcon sx={{ fontSize: 18, color: '#64748b' }} />
          }
          {params.value}
        </Box>
      ),
    },
    { field: 'case_number', headerName: 'Case', flex: 1 },
    { field: 'evidence_number', headerName: 'Evidence No.', flex: 1 },
    { field: 'description', headerName: 'Description', flex: 1 },
    { field: 'deleted_at', headerName: 'Deleted At', flex: 1 },
    {
      field: 'daysLeft', headerName: 'Expires In', flex: 0.8,
      renderCell: (params) => <ExpiryChip value={params.value} />,
    },
  ];

  const handleRestore = async () => {
    const itemsToRestore = selectedRows.map(fp => {
      const item = deletedItems?.find(i => i.file_name_path === fp);
      return { case_number: item!.case_number, file_name_path: fp };
    });
    try {
      const result = await restoreEvidence({ items: itemsToRestore });
      if (result.restored.length > 0) toast.success(`${result.restored.length} item(s) restored`);
      if (result.not_restorable?.length > 0) {
        setNotRestorableItems(result.not_restorable);
        setResultOpen(true);
      }
      if (result.failed?.length > 0) toast.error(`${result.failed.length} item(s) failed to restore`);
      setSelectedRows([]);
      setRestoreOpen(false);
      refetch();
    } catch {
      toast.error('Failed to restore items');
    }
  };

  return (
    <>
      <Box sx={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', mb: 1.5 }}>
        <Typography variant="body2" color="text.secondary">
          Items are permanently deleted after 30 days.
        </Typography>
        <Tooltip title={selectedRows.length === 0 ? 'Select items to restore' : ''} arrow>
          <span>
            <Button
              size="small"
              variation="primary"
              isDisabled={selectedRows.length === 0}
              onClick={() => setRestoreOpen(true)}
            >
              Restore ({selectedRows.length})
            </Button>
          </span>
        </Tooltip>
      </Box>

      <div style={{ height: 440, width: '100%' }}>
        <DataGrid
          loading={isLoading}
          rows={rows}
          columns={columns}
          checkboxSelection
          disableRowSelectionOnClick
          onRowClick={() => {}}
          onRowSelectionModelChange={(model) => {
            if (model.type === 'include') setSelectedRows(Array.from(model.ids).map(String));
            else setSelectedRows(rows.filter(r => !model.ids.has(r.id)).map(r => String(r.id)));
          }}
          pageSizeOptions={[10, 25]}
          initialState={{ pagination: { paginationModel: { pageSize: 10 } } }}
          slotProps={{ loadingOverlay: { variant: 'skeleton', noRowsVariant: 'skeleton' } }}
          sx={{
            boxShadow: 3, borderRadius: 2,
            '& .MuiDataGrid-row': { cursor: 'default' },
            '& .MuiDataGrid-columnHeaderTitle': { fontWeight: 600, fontSize: '16px' },
          }}
        />
      </div>

      {/* Restore confirm */}
      <Dialog open={restoreOpen} onClose={() => setRestoreOpen(false)}>
        <DialogTitle>Restore Items</DialogTitle>
        <DialogContent>
          <Typography>Restore {selectedRows.length} item(s) back to their original location?</Typography>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
            Items whose source folder has been deleted cannot be restored and will be reported after the operation.
          </Typography>
        </DialogContent>
        <DialogActions>
          <Button variation="link" onClick={() => setRestoreOpen(false)}>Cancel</Button>
          <Button variation="primary" onClick={handleRestore} isLoading={restoring} loadingText="Restoring...">
            Restore
          </Button>
        </DialogActions>
      </Dialog>

      {/* Not-restorable dialog */}
      <Dialog open={resultOpen} onClose={() => setResultOpen(false)} maxWidth="sm" fullWidth>
        <DialogTitle>Some Items Could Not Be Restored</DialogTitle>
        <DialogContent>
          <Typography variant="body2" color="text.secondary" gutterBottom>
            The following items could not be restored because their source folder no longer exists:
          </Typography>
          <Box sx={{ mt: 1, display: 'flex', flexDirection: 'column', gap: 1 }}>
            {notRestorableItems.map(({ item, reason }) => (
              <Box key={item} sx={{ p: 1.5, borderRadius: 1, bgcolor: '#fff4e5', border: '1px solid #f59e0b' }}>
                <Typography variant="body2" fontWeight={600} noWrap>
                  {item.split('/').filter(Boolean).pop()}
                </Typography>
                <Typography variant="caption" color="text.secondary">{reason}</Typography>
              </Box>
            ))}
          </Box>
        </DialogContent>
        <DialogActions>
          <Button variation="primary" onClick={() => setResultOpen(false)}>Close</Button>
        </DialogActions>
      </Dialog>
    </>
  );
}

function CasesTab() {
  const [selectedRows, setSelectedRows] = useState<string[]>([]);
  const [restoreOpen, setRestoreOpen] = useState(false);
  const [isRestoring, setIsRestoring] = useState(false);
  const queryClient = useQueryClient();

  const { data: deletedCases, isLoading, refetch } = useQuery({
    queryKey: ['recycle-bin-cases'],
    queryFn: () => CasesAPI.getDeletedCases(),
    refetchOnMount: 'always',
  });

  const rows = (deletedCases ?? []).map(item => ({
    id: item.case_number,
    case_number: item.case_number,
    case_title: item.case_title || '—',
    case_agents: item.case_agents || '—',
    division: item.division || '—',
    unit: item.unit || '—',
    deleted_at: item.deleted_at ? new Date(item.deleted_at).toLocaleString() : '—',
    daysLeft: daysLeft(item.deleted_at),
  }));

  const columns: GridColDef[] = [
    {
      field: 'case_number', headerName: 'Case Number', flex: 1,
      renderCell: (params) => (
        <Box sx={{ display: 'flex', alignItems: 'center', gap: 1 }}>
          <FolderIcon sx={{ fontSize: 18, color: '#f59e0b' }} />
          {params.value}
        </Box>
      ),
    },
    { field: 'case_title', headerName: 'Case Title', flex: 1.5 },
    { field: 'case_agents', headerName: 'Case Agent', flex: 1 },
    { field: 'division', headerName: 'Division', flex: 1 },
    { field: 'unit', headerName: 'Unit', flex: 1 },
    { field: 'deleted_at', headerName: 'Deleted At', flex: 1 },
    {
      field: 'daysLeft', headerName: 'Expires In', flex: 0.8,
      renderCell: (params) => <ExpiryChip value={params.value} />,
    },
  ];

  const handleRestore = async () => {
    try {
      setIsRestoring(true);
      const result = await CasesAPI.restoreCases(selectedRows);
      if (result.restored.length > 0) toast.success(`${result.restored.length} case(s) restored`);
      if (result.failed?.length > 0) toast.error(`${result.failed.length} case(s) failed to restore`);
      setSelectedRows([]);
      setRestoreOpen(false);
      refetch();
      queryClient.invalidateQueries({ queryKey: ['cases'] });
    } catch {
      toast.error('Failed to restore cases');
    } finally {
      setIsRestoring(false);
    }
  };

  return (
    <>
      <Box sx={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', mb: 1.5 }}>
        <Typography variant="body2" color="text.secondary">
          Cases are permanently deleted after 30 days.
        </Typography>
        <Tooltip title={selectedRows.length === 0 ? 'Select cases to restore' : ''} arrow>
          <span>
            <Button
              size="small"
              variation="primary"
              isDisabled={selectedRows.length === 0}
              onClick={() => setRestoreOpen(true)}
            >
              Restore ({selectedRows.length})
            </Button>
          </span>
        </Tooltip>
      </Box>

      <div style={{ height: 440, width: '100%' }}>
        <DataGrid
          loading={isLoading}
          rows={rows}
          columns={columns}
          checkboxSelection
          disableRowSelectionOnClick
          onRowClick={() => {}}
          onRowSelectionModelChange={(model) => {
            if (model.type === 'include') setSelectedRows(Array.from(model.ids).map(String));
            else setSelectedRows(rows.filter(r => !model.ids.has(r.id)).map(r => String(r.id)));
          }}
          pageSizeOptions={[10, 25]}
          initialState={{ pagination: { paginationModel: { pageSize: 10 } } }}
          slotProps={{ loadingOverlay: { variant: 'skeleton', noRowsVariant: 'skeleton' } }}
          sx={{
            boxShadow: 3, borderRadius: 2,
            '& .MuiDataGrid-row': { cursor: 'default' },
            '& .MuiDataGrid-columnHeaderTitle': { fontWeight: 600, fontSize: '16px' },
          }}
        />
      </div>

      {/* Restore confirm */}
      <Dialog open={restoreOpen} onClose={() => setRestoreOpen(false)}>
        <DialogTitle>Restore Cases</DialogTitle>
        <DialogContent>
          <Typography>Restore {selectedRows.length} case(s) back?</Typography>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
            The case and all its evidence will be restored and become accessible again.
          </Typography>
        </DialogContent>
        <DialogActions>
          <Button variation="link" onClick={() => setRestoreOpen(false)}>Cancel</Button>
          <Button variation="primary" onClick={handleRestore} isLoading={isRestoring} loadingText="Restoring...">
            Restore
          </Button>
        </DialogActions>
      </Dialog>
    </>
  );
}

export const RecycleBin = () => {
  const [tab, setTab] = useState(0);

  return (
    <>
      <Tabs
        value={tab}
        onChange={(_, v) => setTab(v)}
        sx={{ mb: 2, borderBottom: 1, borderColor: 'divider' }}
      >
        <Tab label="Cases" />
        <Tab label="Evidences" />
      </Tabs>

      {tab === 0 && <CasesTab />}
      {tab === 1 && <EvidenceTab />}
    </>
  );
};
