import { CorruptFileError } from '../common/Errors';

const VOID_TAGS: string[] = [
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'param',
  'source', 'track', 'wbr'
];
const RAW_TEXT_TAGS: string[] = ['script', 'style'];

export function xmlLocalName(name: string): string {
  const colon = name.indexOf(':');
  return colon >= 0 ? name.substring(colon + 1) : name;
}

export function decodeXmlEntities(input: string): string {
  if (input.indexOf('&') < 0) {
    return input;
  }
  return input.replace(/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]+);/g, (whole: string, body: string) => {
    if (body.length > 1 && (body.charAt(0) === '#') && (body.charAt(1) === 'x' || body.charAt(1) === 'X')) {
      const value = parseInt(body.substring(2), 16);
      if (!isNaN(value) && value >= 0 && value <= 0x10FFFF) {
        return String.fromCodePoint(value);
      }
      return whole;
    }
    if (body.length > 1 && body.charAt(0) === '#') {
      const value = parseInt(body.substring(1), 10);
      if (!isNaN(value) && value >= 0 && value <= 0x10FFFF) {
        return String.fromCodePoint(value);
      }
      return whole;
    }
    switch (body) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return '\'';
      case 'nbsp':
        return '\u00A0';
      case 'mdash':
        return '—';
      case 'ndash':
        return '–';
      case 'hellip':
        return '…';
      case 'ldquo':
        return '“';
      case 'rdquo':
        return '”';
      case 'lsquo':
        return '‘';
      case 'rsquo':
        return '’';
      case 'copy':
        return '©';
      case 'reg':
        return '®';
      case 'trade':
        return '™';
      case 'times':
        return '×';
      case 'middot':
        return '·';
      case 'laquo':
        return '«';
      case 'raquo':
        return '»';
      case 'deg':
        return '°';
      case 'shy':
        return '\u00AD';
      default:
        return whole;
    }
  });
}

export class XmlNode {
  name: string;
  textValue: string;
  attributes: Map<string, string> = new Map<string, string>();
  children: XmlNode[] = [];

  constructor(name: string = '', textValue: string = '') {
    this.name = name;
    this.textValue = textValue;
  }

  isText(): boolean {
    return this.name === '#text';
  }

  local(): string {
    return xmlLocalName(this.name).toLowerCase();
  }

  attr(name: string): string {
    const exact = this.attributes.get(name);
    if (exact !== undefined) {
      return exact;
    }
    const wanted = name.toLowerCase();
    let found = '';
    this.attributes.forEach((value: string, key: string) => {
      if (found.length === 0) {
        const local = xmlLocalName(key).toLowerCase();
        if (local === wanted || key.toLowerCase() === wanted) {
          found = value;
        }
      }
    });
    return found;
  }

  hasAttr(name: string): boolean {
    return this.attr(name).length > 0 || this.attributes.has(name) || this.attributes.has(name.toLowerCase());
  }

  first(localName: string): XmlNode | undefined {
    const wanted = localName.toLowerCase();
    for (let i = 0; i < this.children.length; i++) {
      const child = this.children[i];
      if (!child.isText() && child.local() === wanted) {
        return child;
      }
    }
    return undefined;
  }

  all(localName: string): XmlNode[] {
    const result: XmlNode[] = [];
    const wanted = localName.toLowerCase();
    for (let i = 0; i < this.children.length; i++) {
      const child = this.children[i];
      if (!child.isText() && child.local() === wanted) {
        result.push(child);
      }
    }
    return result;
  }

  elements(): XmlNode[] {
    const result: XmlNode[] = [];
    for (let i = 0; i < this.children.length; i++) {
      if (!this.children[i].isText()) {
        result.push(this.children[i]);
      }
    }
    return result;
  }

  descendants(localName: string): XmlNode[] {
    const result: XmlNode[] = [];
    this.collectDescendants(localName.toLowerCase(), result);
    return result;
  }

  private collectDescendants(wanted: string, result: XmlNode[]): void {
    for (let i = 0; i < this.children.length; i++) {
      const child = this.children[i];
      if (child.isText()) {
        continue;
      }
      if (child.local() === wanted) {
        result.push(child);
      }
      child.collectDescendants(wanted, result);
    }
  }

  firstDescendant(localName: string): XmlNode | undefined {
    const items = this.descendants(localName);
    return items.length > 0 ? items[0] : undefined;
  }

  textContent(): string {
    if (this.isText()) {
      return this.textValue;
    }
    let result = '';
    for (let i = 0; i < this.children.length; i++) {
      result += this.children[i].textContent();
    }
    return result;
  }

  directText(): string {
    if (this.isText()) {
      return this.textValue;
    }
    let result = '';
    for (let i = 0; i < this.children.length; i++) {
      if (this.children[i].isText()) {
        result += this.children[i].textValue;
      }
    }
    return result;
  }
}

function isVoidTag(name: string): boolean {
  return VOID_TAGS.indexOf(name.toLowerCase()) >= 0;
}

function isRawTextTag(name: string): boolean {
  return RAW_TEXT_TAGS.indexOf(name.toLowerCase()) >= 0;
}

function findTagEnd(source: string, start: number): number {
  let quote = '';
  let bracketDepth = 0;
  for (let i = start; i < source.length; i++) {
    const ch = source.charAt(i);
    if (quote.length > 0) {
      if (ch === quote) {
        quote = '';
      }
      continue;
    }
    if (ch === '"' || ch === '\'') {
      quote = ch;
      continue;
    }
    if (ch === '[') {
      bracketDepth++;
      continue;
    }
    if (ch === ']' && bracketDepth > 0) {
      bracketDepth--;
      continue;
    }
    if (ch === '>' && bracketDepth === 0) {
      return i;
    }
  }
  return -1;
}

function pushText(parent: XmlNode, raw: string, decode: boolean): void {
  if (raw.length === 0) {
    return;
  }
  const text = decode ? decodeXmlEntities(raw) : raw;
  if (text.length === 0) {
    return;
  }
  const previous = parent.children.length > 0 ? parent.children[parent.children.length - 1] : undefined;
  if (previous !== undefined && previous.isText()) {
    previous.textValue += text;
  } else {
    parent.children.push(new XmlNode('#text', text));
  }
}

interface ParsedStartTag {
  name: string;
  selfClosing: boolean;
  attributes: Map<string, string>;
}

function parseStartTag(content: string, hasSlashEnd: boolean): ParsedStartTag {
  let end = content.length;
  while (end > 0 && (content.charAt(end - 1) === ' ' || content.charAt(end - 1) === '\t' ||
    content.charAt(end - 1) === '\n' || content.charAt(end - 1) === '\r')) {
    end--;
  }
  let nameEnd = 0;
  while (nameEnd < end && !/\s/.test(content.charAt(nameEnd))) {
    nameEnd++;
  }
  const name = content.substring(0, nameEnd);
  const attributes = new Map<string, string>();
  let i = nameEnd;
  while (i < end) {
    while (i < end && /\s/.test(content.charAt(i))) {
      i++;
    }
    if (i >= end) {
      break;
    }
    const nameStart = i;
    while (i < end && !/\s|=/.test(content.charAt(i))) {
      i++;
    }
    const attrName = content.substring(nameStart, i);
    while (i < end && /\s/.test(content.charAt(i))) {
      i++;
    }
    let attrValue = '';
    if (i < end && content.charAt(i) === '=') {
      i++;
      while (i < end && /\s/.test(content.charAt(i))) {
        i++;
      }
      if (i < end && (content.charAt(i) === '"' || content.charAt(i) === '\'')) {
        const quote = content.charAt(i);
        i++;
        const valueStart = i;
        while (i < end && content.charAt(i) !== quote) {
          i++;
        }
        attrValue = content.substring(valueStart, i);
        if (i < end) {
          i++;
        }
      } else {
        const valueStart = i;
        while (i < end && !/\s/.test(content.charAt(i))) {
          i++;
        }
        attrValue = content.substring(valueStart, i);
      }
    }
    if (attrName.length > 0) {
      attributes.set(attrName, decodeXmlEntities(attrValue));
    }
  }
  return { name: name, selfClosing: hasSlashEnd, attributes: attributes };
}

export function parseXml(source: string): XmlNode {
  let text = source;
  if (text.length > 0 && text.charCodeAt(0) === 0xFEFF) {
    text = text.substring(1);
  }
  if (text.trim().length === 0) {
    throw new CorruptFileError('XML/HTML 内容为空');
  }
  const document = new XmlNode('#document');
  const stack: XmlNode[] = [document];
  let position = 0;
  while (position < text.length) {
    const open = text.indexOf('<', position);
    if (open < 0) {
      pushText(stack[stack.length - 1], text.substring(position), true);
      break;
    }
    if (open > position) {
      pushText(stack[stack.length - 1], text.substring(position, open), true);
    }
    if (text.startsWith('<!--', open)) {
      const closeComment = text.indexOf('-->', open + 4);
      position = closeComment >= 0 ? closeComment + 3 : text.length;
      continue;
    }
    if (text.startsWith('<![CDATA[', open)) {
      const closeCdata = text.indexOf(']]>', open + 9);
      if (closeCdata < 0) {
        pushText(stack[stack.length - 1], text.substring(open + 9), false);
        break;
      }
      pushText(stack[stack.length - 1], text.substring(open + 9, closeCdata), false);
      position = closeCdata + 3;
      continue;
    }
    if (text.startsWith('<?', open)) {
      const closeInstruction = text.indexOf('?>', open + 2);
      position = closeInstruction >= 0 ? closeInstruction + 2 : text.length;
      continue;
    }
    if (text.startsWith('<!', open)) {
      const closeDeclaration = findTagEnd(text, open + 2);
      position = closeDeclaration >= 0 ? closeDeclaration + 1 : text.length;
      continue;
    }
    const close = findTagEnd(text, open + 1);
    if (close < 0) {
      pushText(stack[stack.length - 1], text.substring(open), true);
      break;
    }
    let inside = text.substring(open + 1, close).trim();
    if (inside.startsWith('/')) {
      inside = inside.substring(1).trim();
      let closeNameEnd = 0;
      while (closeNameEnd < inside.length && !/\s/.test(inside.charAt(closeNameEnd))) {
        closeNameEnd++;
      }
      const closeName = inside.substring(0, closeNameEnd);
      let match = -1;
      for (let s = stack.length - 1; s >= 1; s--) {
        if (stack[s].name.toLowerCase() === closeName.toLowerCase() ||
          stack[s].local() === xmlLocalName(closeName).toLowerCase()) {
          match = s;
          break;
        }
      }
      if (match > 0) {
        while (stack.length > match) {
          stack.pop();
        }
      }
      position = close + 1;
      continue;
    }
    let selfClosing = false;
    if (inside.endsWith('/')) {
      selfClosing = true;
      inside = inside.substring(0, inside.length - 1).trim();
    }
    if (inside.length === 0) {
      position = close + 1;
      continue;
    }
    const parsed = parseStartTag(inside, selfClosing);
    if (parsed.name.length === 0 || parsed.name.indexOf(' ') >= 0) {
      position = close + 1;
      continue;
    }
    const node = new XmlNode(parsed.name);
    parsed.attributes.forEach((value: string, key: string) => {
      node.attributes.set(key, value);
    });
    stack[stack.length - 1].children.push(node);
    position = close + 1;
    const lowerName = parsed.name.toLowerCase();
    if (isRawTextTag(lowerName) && !selfClosing) {
      const lowerSource = text.toLowerCase();
      const closeTag = `</${lowerName}`;
      const rawEnd = lowerSource.indexOf(closeTag, position);
      if (rawEnd < 0) {
        pushText(node, text.substring(position), false);
        position = text.length;
      } else {
        pushText(node, text.substring(position, rawEnd), false);
        const rawClose = text.indexOf('>', rawEnd);
        position = rawClose >= 0 ? rawClose + 1 : text.length;
      }
      continue;
    }
    if (!selfClosing && !isVoidTag(parsed.name)) {
      stack.push(node);
    }
  }
  if (document.elements().length === 0) {
    throw new CorruptFileError('XML/HTML 未包含有效元素');
  }
  return document;
}

export function firstElement(document: XmlNode): XmlNode | undefined {
  const elements = document.elements();
  return elements.length > 0 ? elements[0] : undefined;
}

export function findAll(document: XmlNode, localName: string): XmlNode[] {
  const result: XmlNode[] = [];
  if (document.local() === localName.toLowerCase()) {
    result.push(document);
  }
  const nested = document.descendants(localName);
  for (let i = 0; i < nested.length; i++) {
    result.push(nested[i]);
  }
  return result;
}
