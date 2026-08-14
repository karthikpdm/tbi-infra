export function createChunks(file: File, chunkSize = 5 * 1024 * 1024) {
  const chunks = [];

  if (file.size === 0) {
    chunks.push(file.slice(0, 0));
    return chunks;
  }

  let start = 0;
  while (start < file.size) {
    const end = Math.min(start + chunkSize, file.size);
    chunks.push(file.slice(start, end));
    start = end;
  }
  return chunks;
}
