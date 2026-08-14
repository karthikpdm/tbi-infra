import { useEffect,useRef, useState } from 'react';
import {
  Flex,
  Heading,
  Button,
} from "@aws-amplify/ui-react";
import Breadcrumbs from "../utils/Breadcrumbs"
import { useCases, useShareCaseTo } from '../../hooks/cases';
import CasesGrid from '../utils/CaseTable';
import ShareDialog from '../utils/ShareDialog';
import { useUser } from '../../context/UserContext';
import { useCognitoUser } from '../../hooks/users';
import { useEvidence } from '../../hooks/useEvidence';



export const Shared = () => {
  const [files, setFiles] = useState<any[]>([]);
  const [pathStack, setPathStack] = useState<string[]>([]);
  const [selectedRows, setSelectedRows] = useState<string[]>([]);
  const [casesLoading, setCasesLoading] = useState(true);
  const { userInfo } = useUser()
  const currentPath = pathStack.join('');
  const isRoot = pathStack.length === 0;
  const viewMode = isRoot ? "cases" : "files";

  let { data: cases, isLoading } = useCases();
  const { mutate: shareCaseTo } = useShareCaseTo();

  const { data: evidences, isLoading: loadingEvidence } = useEvidence(currentPath)

  useEffect(() => {
    if(evidences)
      setFiles(evidences)
  }, [evidences])

  useEffect(() => {

    if(!isLoading){
      setCasesLoading(false)
    }
    
    if(cases && cases?.length > 0){
      setCasesLoading(false)
    }
  }, [cases])
  
  const { data: cognitoUsers,  } = useCognitoUser()
  const filteredUsers = cognitoUsers?.filter(item => item.email != userInfo.email)
  cases = cases?.filter(item => item?.shared_to?.length > 0)
const clickLockedRef = useRef(false);

function handleRowClick(params: any) {
  if (clickLockedRef.current) return;
  clickLockedRef.current = true;

  const row = params.row;

  setTimeout(() => {
    setFiles([]);
    setSelectedRows([]);

    let name: string;

    if (viewMode === 'cases') {
      name = row.case_number;
      setPathStack([`${name}/`]);
    } else {
      name = row.name;
      setPathStack(prev => [...prev, `${name}/`]);
    }
  }, 0);
  setTimeout(() => {
    clickLockedRef.current = false;
  }, 300);
}
  const [open, setOpen] = useState(false)
  const users = filteredUsers

  const extractCaseNumber = (path: string) => {
    const parts = path.split("/");
    return parts[parts.length - 2];
  };



  return (
    <>

      <Flex
        justifyContent="space-between"
        alignItems="center"
        padding="0.75rem 0"
      >
        <Heading level={5}>Files</Heading>

        <Flex gap="0.5rem">

          {isRoot && (
            <Button size='small' onClick={() => setOpen(true)} disabled={selectedRows.length === 0}>
              Share
            </Button>
          )}
          {open && (
            <ShareDialog
              open={open}
              users={users}
              selectedFiles={selectedRows}
              sharedTo={
                selectedRows.length === 1
                  ? cases?.find(
                      c => c.case_number === extractCaseNumber([...selectedRows][0])
                    )?.shared_to
                  : []
              }
              onClose={() => setOpen(false)}
              onShare={async (selected) => {
              const now = new Date().toISOString();
              const items: any[] = [];

              const selectedUsers = selected.users;
              const selectedFiles = selected.files;
              for (const file of selectedFiles) {
                const caseNumber = extractCaseNumber(file);

                const caseMeta = cases?.find(
                  c => c.case_number === caseNumber
                );

                if (!caseMeta) continue; 

                for (const user of selectedUsers || []) {
                  items.push({
                          receiver_user_id: `RECEIVER#${user.user_name}`,
                          case_number: `${caseNumber}`,

                          gsi1pk: `OWNER#${userInfo.user_id}`,
                          gsi1sk: `CASE#${caseNumber}#RECEIVER#${user.user_name}`,
                          receiver_user: user.user_name,
                          receiver_email: user.email,
                          owner_user: userInfo.user_id,

                          case_title: caseMeta.case_title,
                          jurisdiction: caseMeta.jurisdiction,
                          case_agents: caseMeta.case_agents,
                          source_key: caseMeta.source_key,
                          owner_email: caseMeta.email,
                          permissions: { read: user.read, write: user.write },
                          division: caseMeta.division,
                          unit: caseMeta.unit,
                          squad: caseMeta.squad,
                          shared_at: now
                        });
                }
              }
              await shareCaseTo(items);
              setOpen(false)
            }}

            />
          )}

        </Flex>
      </Flex>
      <Breadcrumbs 
        pathStack={pathStack}
        onNavigate={(x: string[]) => {
          setFiles([]);
          setPathStack(x);
          setSelectedRows([]);
        }}
        onExitCase={() => {
          setFiles([]);
          setPathStack([]);
          setSelectedRows([]);
        }}
      />
        <CasesGrid
          data={viewMode === "cases" ? cases || [] : files || []}
          loading={viewMode === "cases" ? casesLoading : loadingEvidence}
          handleRowClick={handleRowClick}
          viewMode={viewMode}
          handleSelected={(selected: any) => setSelectedRows(selected)}
        />
    </>
  );
};