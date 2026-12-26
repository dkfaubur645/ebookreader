import { Annotation, AnnotationKind } from '../model/Models';

export interface AnnotationColorOption {
  name: string;
  hex: string;
}

export const ANNOTATION_COLOR_OPTIONS: AnnotationColorOption[] = [
  { name: '玫红', hex: '#A96068' },
  { name: '杏橙', hex: '#E9A15C' },
  { name: '明黄', hex: '#DDBD4A' },
  { name: '草绿', hex: '#6DBB87' },
  { name: '湖蓝', hex: '#6CAEDB' },
  { name: '淡紫', hex: '#AD8BD8' }
];

export function isAnnotationColor(value: string): boolean {
  return value.length === 7 && value.startsWith('#') &&
    /^#[0-9a-fA-F]{6}$/.test(value);
}

export function defaultAnnotationColor(kind: AnnotationKind): string {
  // Existing annotations created before colors existed keep the original
  // brand-toned highlight; the palette has the same value as its first item.
  return '#A96068';
}

export function annotationColor(annotation: Annotation): string {
  if (annotation.color !== undefined && isAnnotationColor(annotation.color)) {
    return annotation.color.toUpperCase();
  }
  return defaultAnnotationColor(annotation.kind);
}

export function annotationBackground(color: string): string {
  const base = isAnnotationColor(color) ? color.toUpperCase() : '#A96068';
  // ArkUI accepts #AARRGGBB. 0x44 alpha gives a readable pastel highlight.
  return `#44${base.substring(1)}`;
}
