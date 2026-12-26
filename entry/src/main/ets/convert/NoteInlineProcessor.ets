import { NoteItem, InlineSpan } from '../model/Models';
import { ConversionOptions, NoteStyle } from '../model/Options';
import { normalizeNewlinesToLf } from '../common/Util';

export interface NoteInlineResult {
  text: string;
  resolved: boolean;
}

export function findNoteById(notes: NoteItem[], noteId: string): NoteItem | undefined {
  for (let i = 0; i < notes.length; i++) {
    if (notes[i].id === noteId) {
      return notes[i];
    }
  }
  return undefined;
}

// Inline note bodies keep all text. Long notes may contain line breaks; they
// are indented after the newline so the injected bracket remains readable.
export function renderInlineNoteBody(body: string, style: NoteStyle): string {
  let normalized = normalizeNewlinesToLf(body).trim();
  normalized = normalized.replace(/\n+/g, '\n    ');
  if (normalized.length === 0) {
    return '';
  }
  return `${style.openText}${normalized}${style.closeText}`;
}

export function renderNoteSpan(span: InlineSpan, options: ConversionOptions,
  note: NoteItem | undefined): NoteInlineResult {
  if (!options.includeNotes) {
    // UI explicitly states that "不包含注释" removes note markers and keeps
    // body text unchanged.
    return { text: '', resolved: true };
  }
  if (note === undefined) {
    return { text: span.text.length > 0 ? span.text : '[注]', resolved: false };
  }
  const inline = renderInlineNoteBody(note.body, options.noteStyle);
  if (inline.length === 0) {
    return { text: span.text.length > 0 ? span.text : '[注]', resolved: false };
  }
  return { text: inline, resolved: true };
}
