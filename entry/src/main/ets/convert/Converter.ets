import { ConversionOptions } from '../model/Options';
import { PlainDocument } from '../model/Models';

export interface ConversionOutput {
  text: string;
  warnings: string[];
  unresolvedNotes: number;
  unresolvedMarkers: string[];
}

// Converter plugins are decoupled from parsers: they consume only the
// structured PlainDocument returned by extractPlainText.
export interface Converter {
  readonly id: string;
  readonly targetExtension: string;
  readonly displayName: string;

  convert(document: PlainDocument, options: ConversionOptions): Promise<ConversionOutput>;
}
