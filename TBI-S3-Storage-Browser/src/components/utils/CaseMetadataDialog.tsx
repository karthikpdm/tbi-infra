import { useState, useMemo, useEffect } from "react";
import {
    Dialog,
    DialogTitle,
    DialogContent,
    DialogActions,
    Button,
    TextField,
    Stack,
    MenuItem,
    Box,
    Chip,
    Checkbox,
    ListItemText,
    CircularProgress,
    Alert,
} from "@mui/material";
import { useOrgConfig } from "../../hooks/cases";

interface CaseData {
    case_number: string;
    case_title?: string;
    jurisdiction?: string[] | string;
    case_agents?: string;
    division?: string;
    unit?: string;
    squad?: string;
}

interface CaseMetadataDialogProps {
    open: boolean;
    caseData: CaseData | null;
    onClose: () => void;
    onSave: (metadata: {
        case_number: string;
        case_title: string;
        jurisdiction: string[];
        case_agents: string;
        division: string;
        unit?: string;
        squad?: string;
    }) => Promise<void>;
}

export const CaseMetadataDialog = ({
    open,
    caseData,
    onClose,
    onSave,
}: CaseMetadataDialogProps) => {
    const [caseTitle, setCaseTitle] = useState("");
    const [jurisdiction, setJurisdiction] = useState<string[]>([]);
    const [caseAgents, setCaseAgents] = useState("");
    const [division, setDivision] = useState("");
    const [unit, setUnit] = useState("");
    const [squad, setSquad] = useState("");
    const [saving, setSaving] = useState(false);
    const [error, setError] = useState<string | null>(null);

    const {
        data: orgConfig,
        isLoading: orgLoading,
        isError: orgError,
    } = useOrgConfig();

    const divisionsList = useMemo(() => orgConfig?.divisions ?? [], [orgConfig]);
    const jurisdictionsList = useMemo<string[]>(
        () => orgConfig?.jurisdictions ?? [],
        [orgConfig]
    );
    const availableUnits = useMemo(() => {
        if (!orgConfig || !division) return [];
        return Object.keys(orgConfig.org_structure?.[division]?.units ?? {});
    }, [orgConfig, division]);
    const availableSquads = useMemo(() => {
        if (!orgConfig || !division || !unit) return [];
        return orgConfig.org_structure?.[division]?.units?.[unit]?.squads ?? [];
    }, [orgConfig, division, unit]);

    const divisionValid = !!division && divisionsList.includes(division);
    const divisionHasUnits = divisionValid && availableUnits.length > 0;
    const unitValid = !divisionHasUnits ? true : !!unit && availableUnits.includes(unit);
    const squadRequired = divisionHasUnits && unitValid && availableSquads.length > 0;
    const squadValid = !squadRequired || (!!squad && availableSquads.includes(squad));

    // Prefill fields whenever dialog opens
    useEffect(() => {
        if (open && caseData) {
            setCaseTitle(caseData.case_title ?? "");
            setJurisdiction(
                Array.isArray(caseData.jurisdiction)
                    ? caseData.jurisdiction
                    : typeof caseData.jurisdiction === "string"
                        ? JSON.parse(caseData.jurisdiction || "[]")
                        : []
            );
            setCaseAgents(caseData.case_agents ?? "");
            setDivision(caseData.division ?? "");
            setUnit(caseData.unit ?? "");
            setSquad(caseData.squad ?? "");
            setError(null);
        }
    }, [open, caseData]);

    const handleDivisionChange = (value: string) => {
        setDivision(value);
        setUnit("");
        setSquad("");
        setError(null);
    };

    const handleUnitChange = (value: string) => {
        setUnit(value);
        setSquad("");
        setError(null);
    };

    const handleSave = async () => {
        if (!caseData) return;
        if (!caseTitle.trim()) return setError("Case Title is required");
        if (jurisdiction.length === 0) return setError("At least one Jurisdiction is required");
        if (!division) return setError("Division is required");
        if (!divisionValid) return setError("Please select a valid Division");
        if (caseAgents.trim().length <= 0) return setError("Agent name is required");
        if (divisionHasUnits) {
            if (!unit) return setError("Unit is required for the selected Division");
            if (!unitValid) return setError("Please select a valid Unit");
        }
        if (squadRequired && !squad) return setError("Squad is required for the selected unit");
        if (!squadValid) return setError("Please select a valid Squad");

        setSaving(true);
        try {
            await onSave({
                case_number: caseData.case_number,
                case_title: caseTitle,
                jurisdiction,
                case_agents: caseAgents,
                division,
                ...(divisionHasUnits ? { unit } : {}),
                ...(divisionHasUnits && squad ? { squad } : {}),
            });
            onClose();
        } finally {
            setSaving(false);
        }
    };

    return (
        <Dialog open={open} onClose={() => !saving && onClose()} maxWidth="sm" fullWidth>
            <DialogTitle>Edit Case Metadata</DialogTitle>
            <DialogContent>
                {orgLoading ? (
                    <Box display="flex" justifyContent="center" py={4}>
                        <CircularProgress size={28} />
                    </Box>
                ) : orgError ? (
                    <Alert severity="error" sx={{ mt: 1 }}>
                        Failed to load org structure. Please close and try again.
                    </Alert>
                ) : (
                    <Stack spacing={2} mt={1}>
                        {/* Case Number — read only */}
                        <TextField
                            label="Kaseware Case Number"
                            value={caseData?.case_number ?? ""}
                            disabled
                            helperText="Case number cannot be changed"
                        />

                        <TextField
                            required
                            label="Kaseware Case Title"
                            value={caseTitle}
                            onChange={(e) => setCaseTitle(e.target.value)}
                            disabled={saving}
                        />

                        {/* Jurisdiction multi-select */}
                        <TextField
                            select
                            required
                            label="Jurisdiction"
                            disabled={saving}
                            SelectProps={{
                                multiple: true,
                                renderValue: (selected) => (
                                    <Box sx={{ display: "flex", flexWrap: "wrap", gap: 0.5, mt: 0.5 }}>
                                        {(selected as string[]).map((value) => (
                                            <Chip
                                                key={value}
                                                label={value}
                                                size="small"
                                                onMouseDown={(e) => e.stopPropagation()}
                                                onDelete={() =>
                                                    setJurisdiction(jurisdiction.filter((item) => item !== value))
                                                }
                                            />
                                        ))}
                                    </Box>
                                ),
                                MenuProps: { PaperProps: { style: { maxHeight: 240, width: 320 } } },
                            }}
                            value={jurisdiction}
                            onChange={(e) =>
                                setJurisdiction(
                                    typeof e.target.value === "string"
                                        ? e.target.value.split(",")
                                        : (e.target.value as string[])
                                )
                            }
                        >
                            {jurisdictionsList.map((j: string) => (
                                <MenuItem key={j} value={j}>
                                    <Checkbox checked={jurisdiction.includes(j)} />
                                    <ListItemText primary={j} />
                                </MenuItem>
                            ))}
                        </TextField>

                        {/* Division */}
                        <TextField
                            select
                            required
                            label="Division"
                            value={division}
                            onChange={(e) => handleDivisionChange(e.target.value)}
                            disabled={saving}
                        >
                            {divisionsList.map((d) => (
                                <MenuItem key={d} value={d}>{d}</MenuItem>
                            ))}
                        </TextField>

                        {/* Unit */}
                        {divisionHasUnits && (
                            <TextField
                                select required label="Unit"
                                value={unit}
                                onChange={(e) => handleUnitChange(e.target.value)}
                                disabled={saving}
                            >
                                {availableUnits.map((u) => (
                                    <MenuItem key={u} value={u}>{u}</MenuItem>
                                ))}
                            </TextField>
                        )}

                        {/* Squad */}
                        {divisionHasUnits && unitValid && squadRequired && (
                            <TextField
                                select required label="Squad"
                                value={squad}
                                onChange={(e) => setSquad(e.target.value)}
                                disabled={saving}
                            >
                                {availableSquads.map((s) => (
                                    <MenuItem key={s} value={s}>{s}</MenuItem>
                                ))}
                            </TextField>
                        )}

                        <TextField
                            label="Case Agent(s)"
                            placeholder="Agent Smith, Agent Doe"
                            value={caseAgents}
                            onChange={(e) => setCaseAgents(e.target.value)}
                            disabled={saving}
                        />

                        {error && <span style={{ color: "red" }}>{error}</span>}
                    </Stack>
                )}
            </DialogContent>
            <DialogActions>
                <Button onClick={onClose} disabled={saving}>Cancel</Button>
                <Button variant="contained" onClick={handleSave} disabled={saving || orgLoading}>
                    {saving ? "Saving..." : "Save"}
                </Button>
            </DialogActions>
        </Dialog>
    );
};