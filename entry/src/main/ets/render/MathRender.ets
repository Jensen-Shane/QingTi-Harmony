import { image } from '@kit.ImageKit';
import { layoutMath } from './MathLayout';

export class RenderedMath {
  pixelMap: image.PixelMap | null = null;
  widthVp: number = 0;
  heightVp: number = 0;
  ascentVp: number = 0;
  descentVp: number = 0;
  ok: boolean = false;
}

const mathCache: Map<string, RenderedMath> = new Map<string, RenderedMath>();

export function renderMath(latex: string, sizeVp: number, display: boolean,
  color: string): RenderedMath {
  const key = sizeVp.toFixed(2) + '|' + (display ? '1' : '0') + '|' + color + '|' + latex;
  const cached = mathCache.get(key);
  if (cached !== undefined) {
    return cached;
  }
  const result = new RenderedMath();
  try {
    const box = layoutMath(latex, sizeVp, display);
    const pad = 2;
    const w = Math.max(1, Math.ceil(box.width + pad * 2));
    const h = Math.max(1, Math.ceil(box.ascent + box.descent + pad * 2));
    const canvas = new OffscreenCanvas(w, h);
    const ctx = canvas.getContext('2d', new RenderingContextSettings(true));
    box.draw(ctx, pad, pad + box.ascent, color);
    const pm = ctx.getPixelMap(0, 0, w, h);
    result.pixelMap = pm;
    result.widthVp = w;
    result.heightVp = h;
    result.ascentVp = pad + box.ascent;
    result.descentVp = pad + box.descent;
    result.ok = true;
  } catch (e) {
    result.ok = false;
  }
  if (mathCache.size > 220) {
    mathCache.clear();
  }
  mathCache.set(key, result);
  return result;
}
