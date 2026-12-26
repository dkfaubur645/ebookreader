export const UNFILED_FILTER: string = '@__unfiled__';
export const FOLDER_NAME_MAX_LENGTH: number = 36;

// Folder names are display-only labels (not filesystem paths). Collapse
// whitespace, trim, and cap length so "文学" and "  文学  " cannot coexist.
export function normalizeFolderName(raw: string): string {
  const collapsed = raw.replace(/\s+/g, ' ').trim();
  if (collapsed.length <= FOLDER_NAME_MAX_LENGTH) {
    return collapsed;
  }
  return collapsed.substring(0, FOLDER_NAME_MAX_LENGTH).trim();
}

export function folderNameExists(folders: string[], name: string): boolean {
  const target = normalizeFolderName(name).toLowerCase();
  if (target.length === 0) {
    return false;
  }
  for (let i = 0; i < folders.length; i++) {
    if (normalizeFolderName(folders[i]).toLowerCase() === target) {
      return true;
    }
  }
  return false;
}

export function canonicalFolderName(folders: string[], name: string): string {
  const target = normalizeFolderName(name).toLowerCase();
  if (target.length === 0) {
    return '';
  }
  for (let i = 0; i < folders.length; i++) {
    if (normalizeFolderName(folders[i]).toLowerCase() === target) {
      return folders[i];
    }
  }
  return '';
}
