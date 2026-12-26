import { pasteboard } from '@kit.BasicServicesKit';

export async function copyTextToClipboard(text: string): Promise<void> {
  const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
  const board = pasteboard.getSystemPasteboard();
  await board.setData(data);
}
