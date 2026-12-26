// Pure image presentation rules. Image bytes/pixels are only inspected when
// the caller explicitly asks for border detection; the normal sizing path
// only needs width/height metadata.

export enum ImageDisplayMode {
  INLINE = 'inline',
  BLOCK = 'block'
}

export interface ImageRenderLayout {
  mode: ImageDisplayMode;
  displayWidth: number;
  displayHeight: number;
  knownSize: boolean;
  wasDownscaled: boolean;
}

export interface ImageLayoutRequest {
  width: number;
  height: number;
  containerWidth: number;
  // Maximum height available for a block image (normally a fraction of the
  // reading viewport). 0/negative means use a safe default.
  maxHeight: number;
  inlineMaxPx: number;
  isComic: boolean;
  allowInline: boolean;
}

export interface ImageCropInsets {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

export interface UniformBorderScan {
  sourceWidth: number;
  sourceHeight: number;
  croppedWidth: number;
  croppedHeight: number;
  insets: ImageCropInsets;
  transparentBackground: boolean;
}

export function isInlineImage(width: number, height: number, inlineMaxPx: number,
  isComic: boolean = false): boolean {
  if (isComic || width <= 0 || height <= 0 || inlineMaxPx <= 0) {
    return false;
  }
  return width <= inlineMaxPx && height <= inlineMaxPx;
}

export function inlineImageSize(width: number, height: number, maxSide: number = 40): ImageRenderLayout {
  const safeWidth = Math.max(1, width);
  const safeHeight = Math.max(1, height);
  const safeMax = Math.max(12, maxSide);
  const scale = Math.min(1, safeMax / Math.max(safeWidth, safeHeight));
  return {
    mode: ImageDisplayMode.INLINE,
    displayWidth: Math.max(1, Math.round(safeWidth * scale)),
    displayHeight: Math.max(1, Math.round(safeHeight * scale)),
    knownSize: true,
    wasDownscaled: scale < 1
  };
}

export function fitBlockImage(width: number, height: number, containerWidth: number,
  maxHeight: number): ImageRenderLayout {
  if (width <= 0 || height <= 0) {
    const safeWidth = Math.max(1, containerWidth);
    const defaultHeight = Math.max(160, Math.min(maxHeight > 0 ? maxHeight : 400, safeWidth * 0.62));
    return {
      mode: ImageDisplayMode.BLOCK,
      displayWidth: safeWidth,
      displayHeight: Math.max(1, Math.floor(defaultHeight)),
      knownSize: false,
      wasDownscaled: false
    };
  }
  const safeContainer = Math.max(1, containerWidth);
  const safeMaxHeight = maxHeight > 0 ? maxHeight : Math.max(180, safeContainer * 0.8);
  const scale = Math.min(1, safeContainer / width, safeMaxHeight / height);
  return {
    mode: ImageDisplayMode.BLOCK,
    displayWidth: Math.max(1, Math.floor(width * scale)),
    displayHeight: Math.max(1, Math.floor(height * scale)),
    knownSize: true,
    wasDownscaled: scale < 1
  };
}

export function chooseImageLayout(request: ImageLayoutRequest): ImageRenderLayout {
  if (request.allowInline && isInlineImage(request.width, request.height, request.inlineMaxPx, request.isComic)) {
    return inlineImageSize(request.width, request.height, Math.min(48, request.inlineMaxPx));
  }
  return fitBlockImage(request.width, request.height, request.containerWidth, request.maxHeight);
}

// Detects a border connected to the image edges that is either fully
// transparent (corner alpha <= tolerance) or a single uniform corner RGB color
// (within tolerance). It returns the tight content rectangle. This is an
// optional helper: the UI must only use it when it actually has RGBA pixels,
// and must fall back to normal containment otherwise.
export function detectUniformBorder(rgba: Uint8Array, width: number, height: number,
  tolerance: number = 6, maxPixels: number = 4000000): UniformBorderScan | undefined {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4 ||
    width * height > maxPixels) {
    return undefined;
  }
  const tol = Math.max(0, Math.min(64, tolerance));
  const cornerAlpha = rgba[3];
  const transparentBackground = cornerAlpha <= tol;
  const backgroundRed = rgba[0];
  const backgroundGreen = rgba[1];
  const backgroundBlue = rgba[2];

  const isBackground = (x: number, y: number): boolean => {
    const index = (y * width + x) * 4;
    if (transparentBackground) {
      return rgba[index + 3] <= tol;
    }
    return Math.abs(rgba[index] - backgroundRed) <= tol &&
      Math.abs(rgba[index + 1] - backgroundGreen) <= tol &&
      Math.abs(rgba[index + 2] - backgroundBlue) <= tol &&
      Math.abs(rgba[index + 3] - cornerAlpha) <= tol;
  };

  let left = 0;
  while (left < width) {
    let blank = true;
    for (let y = 0; y < height; y++) {
      if (!isBackground(left, y)) {
        blank = false;
        break;
      }
    }
    if (!blank) {
      break;
    }
    left++;
  }
  let right = width - 1;
  while (right >= left) {
    let blank = true;
    for (let y = 0; y < height; y++) {
      if (!isBackground(right, y)) {
        blank = false;
        break;
      }
    }
    if (!blank) {
      break;
    }
    right--;
  }
  if (left > right) {
    return undefined;
  }
  let top = 0;
  while (top < height) {
    let blank = true;
    for (let x = left; x <= right; x++) {
      if (!isBackground(x, top)) {
        blank = false;
        break;
      }
    }
    if (!blank) {
      break;
    }
    top++;
  }
  let bottom = height - 1;
  while (bottom >= top) {
    let blank = true;
    for (let x = left; x <= right; x++) {
      if (!isBackground(x, bottom)) {
        blank = false;
        break;
      }
    }
    if (!blank) {
      break;
    }
    bottom--;
  }
  if (top > bottom) {
    return undefined;
  }
  return {
    sourceWidth: width,
    sourceHeight: height,
    croppedWidth: right - left + 1,
    croppedHeight: bottom - top + 1,
    insets: {
      left: left,
      top: top,
      right: width - 1 - right,
      bottom: height - 1 - bottom
    },
    transparentBackground: transparentBackground
  };
}
