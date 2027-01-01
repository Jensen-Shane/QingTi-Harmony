import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';

export class LoadedImage {
  pixelMap: image.PixelMap | null = null;
  width: number = 0;
  height: number = 0;
  ok: boolean = false;
}

const imageCache: Map<string, LoadedImage> = new Map<string, LoadedImage>();

export function clearImageCache(): void {
  imageCache.clear();
}

function joinPath(a: string, b: string): string {
  if (a.endsWith('/')) {
    return a + b;
  }
  return a + '/' + b;
}

function safeDecode(src: string): string {
  try {
    return decodeURIComponent(src);
  } catch (e) {
    return src;
  }
}

export function assetImagePath(assetRoot: string | null, src: string): string | null {
  if (assetRoot === null || assetRoot.length === 0) {
    return null;
  }
  let decoded = safeDecode(src);
  if (decoded.startsWith('/') || decoded.includes('..') || decoded.includes('\\')) {
    return null;
  }
  if (decoded.startsWith('./')) {
    decoded = decoded.substring(2);
  }
  return joinPath(assetRoot, decoded);
}

export function loadAssetImage(assetRoot: string | null, src: string): LoadedImage {
  const path = assetImagePath(assetRoot, src);
  if (path === null) {
    return new LoadedImage();
  }
  const cached = imageCache.get(path);
  if (cached !== undefined) {
    return cached;
  }
  const result = new LoadedImage();
  let fd = -1;
  try {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    fd = file.fd;
    const source = image.createImageSource(fd);
    const info = source.getImageInfoSync();
    const ow = info.size.width;
    const oh = info.size.height;
    const maxDim = 1800;
    const opts: image.DecodingOptions = {};
    if (ow > maxDim || oh > maxDim) {
      const scale = maxDim / Math.max(ow, oh);
      opts.desiredSize = {
        width: Math.max(1, Math.round(ow * scale)),
        height: Math.max(1, Math.round(oh * scale))
      };
    }
    const pm = source.createPixelMapSync(opts);
    source.release();
    result.pixelMap = pm;
    result.width = ow;
    result.height = oh;
    result.ok = true;
  } catch (e) {
    result.ok = false;
  } finally {
    if (fd >= 0) {
      try {
        fs.closeSync(fd);
      } catch (e) {
        // ignore
      }
    }
  }
  if (imageCache.size > 28) {
    imageCache.clear();
  }
  imageCache.set(path, result);
  return result;
}
