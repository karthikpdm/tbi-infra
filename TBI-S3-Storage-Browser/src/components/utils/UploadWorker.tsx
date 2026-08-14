import { useEffect, useRef } from 'react'
import { useFileUploader } from '../../hooks/useMultipartUpload';
import { useUploadManager } from '../../context/UploadContext';
import { useUser } from '../../context/UserContext';
import { buildUploadPath } from './collectUploadCandidates';

type UploadItem = {
  id: string;
  file: File;
  relativePath: string;
  evidenceNumber: string;
  description: string;
  progress: number;
  status: "uploading" | "paused" | "error" | "completed";
  isPaused: boolean;
  prefix: string;
  controller: {
    pause: () => void;
    resume: () => void;
    retry: () => void;
    cancel: () => void;
  };
};

const UploadWorker = ({item}: {item: UploadItem}) => {

    const startedRef = useRef(false);
    const { userInfo } = useUser()

    const {
        uploadMutation,
        progress,
        pause,
        resume,
        cancelUpload,
        retryUpload,
        isPaused,
        isNetworkError,
        isCompleted
    } = useFileUploader();

    const { updateProgress, attachController, updateIsPausedStatus, updateStatus, cancelUpload: cancel } = useUploadManager()
    useEffect(() => {
        if (startedRef.current) return;
        startedRef.current = true;
            uploadMutation.mutateAsync({
                file: item.file,
                key: buildUploadPath(item.prefix, item.relativePath || item.file.name),
                metadata: {
                    evidenceNumber: item.evidenceNumber,
                    description: item.description,
                    user_name: userInfo.user_name,
                    case_number: `${item.prefix}`.split("/")[1],
                    user_id: userInfo.user_id,
                    user_role: userInfo.customRoles[0],
                    email: userInfo.email,
                },
            })
    }, []);


    useEffect(() => {
        updateProgress(item.id, progress)
    }, [progress])

    useEffect(() => {
        attachController(item.id, {
            pause,
            resume,
            retry: () => {
            retryUpload()
            updateStatus(item.id, 'uploading')
            },
            cancel: () => {
                cancel(item.id)
                cancelUpload()
            },
        })
    }, [])

    useEffect(() => {
        updateIsPausedStatus(item.id, isPaused)
        if(item.status !== 'completed')
            updateStatus(item.id, isPaused ? 'paused': 'uploading')
    },[isPaused])

    useEffect(() => {
        if(isCompleted)
            updateStatus(item.id, 'completed')
    },[isCompleted])

    useEffect(() => {
        if(isNetworkError && item.status !== 'completed')
            updateStatus(item.id, 'error')
    },[isNetworkError])

    return null
}

export default UploadWorker
