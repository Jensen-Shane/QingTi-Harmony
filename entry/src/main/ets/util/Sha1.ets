import { util } from '@kit.ArkTS';

function rotl(x: number, n: number): number {
  return ((x << n) | (x >>> (32 - n))) >>> 0;
}

function hex8(v: number): string {
  let s = (v >>> 0).toString(16);
  while (s.length < 8) {
    s = '0' + s;
  }
  return s;
}

export function sha1Hex(input: string): string {
  const bytes: Uint8Array = new util.TextEncoder().encodeInto(input);
  const bitLen = bytes.length * 8;
  let paddedLen = bytes.length + 1;
  while (paddedLen % 64 !== 56) {
    paddedLen++;
  }
  paddedLen += 8;
  const msg = new Uint8Array(paddedLen);
  msg.set(bytes, 0);
  msg[bytes.length] = 0x80;
  const high = Math.floor(bitLen / 0x100000000);
  const low = bitLen >>> 0;
  msg[paddedLen - 8] = (high >>> 24) & 0xff;
  msg[paddedLen - 7] = (high >>> 16) & 0xff;
  msg[paddedLen - 6] = (high >>> 8) & 0xff;
  msg[paddedLen - 5] = high & 0xff;
  msg[paddedLen - 4] = (low >>> 24) & 0xff;
  msg[paddedLen - 3] = (low >>> 16) & 0xff;
  msg[paddedLen - 2] = (low >>> 8) & 0xff;
  msg[paddedLen - 1] = low & 0xff;

  let h0 = 0x67452301;
  let h1 = 0xEFCDAB89;
  let h2 = 0x98BADCFE;
  let h3 = 0x10325476;
  let h4 = 0xC3D2E1F0;
  const w: number[] = new Array<number>(80).fill(0);

  for (let off = 0; off < msg.length; off += 64) {
    for (let i = 0; i < 16; i++) {
      w[i] = ((msg[off + i * 4] << 24) | (msg[off + i * 4 + 1] << 16) |
        (msg[off + i * 4 + 2] << 8) | msg[off + i * 4 + 3]) >>> 0;
    }
    for (let i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    for (let i = 0; i < 80; i++) {
      let f = 0;
      let k = 0;
      if (i < 20) {
        f = (b & c) | ((~b) & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      const temp = (rotl(a, 5) + f + e + k + w[i]) >>> 0;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = temp;
    }
    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
  }
  return hex8(h0) + hex8(h1) + hex8(h2) + hex8(h3) + hex8(h4);
}

export function assetDirForName(bankName: string): string {
  return 'bank_' + sha1Hex(bankName).substring(0, 12);
}
