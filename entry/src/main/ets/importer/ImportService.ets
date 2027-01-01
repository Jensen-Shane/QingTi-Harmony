import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { AppEnv } from '../data/AppEnv';
import { removeDirRecursive } from '../data/Db';
import { ParsedBank, parseBank } from './BankParser';

export class PreparedImport {
  displayName: string = '';
  parsed: ParsedBank | null = null;
  stageDir: string = '';
  assetSourceDir: string | null = null;
  fatalError: string = '';
}

function join(a: string, b: string): string {
  if (a.endsWith('/')) {
    return a + b;
  }
  return a + '/' + b;
}

function fileNameFromUri(uri: string): string {
  let s = uri;
  const q = s.indexOf('?');
  if (q >= 0) {
    s = s.substring(0, q);
  }
  const parts = s.split('/');
  for (let i = parts.length - 1; i >= 0; i--) {
    if (parts[i].length > 0) {
      try {
        return decodeURIComponent(parts[i]);
      } catch (e) {
        return parts[i];
      }
    }
  }
  return '题库文件';
}

function listDirRecursive(dir: string, rel: string, out: string[], sizeBox: number[]): void {
  let names: string[] = [];
  try {
    names = fs.listFileSync(dir);
  } catch (e) {
    return;
  }
  for (const name of names) {
    const full = join(dir, name);
    const relPath = rel.length === 0 ? name : rel + '/' + name;
    const st = fs.statSync(full);
    if (st.isDirectory()) {
      if (name === '__MACOSX') {
        continue;
      }
      listDirRecursive(full, relPath, out, sizeBox);
    } else {
      sizeBox[0] += st.size;
      out.push(relPath);
    }
  }
}

function parentDirOf(path: string): string {
  const idx = path.lastIndexOf('/');
  if (idx <= 0) {
    return path;
  }
  return path.substring(0, idx);
}

function baseNameOf(path: string): string {
  const idx = path.lastIndexOf('/');
  if (idx < 0) {
    return path;
  }
  return path.substring(idx + 1);
}

export async function prepareImport(uri: string): Promise<PreparedImport> {
  const prep = new PreparedImport();
  prep.displayName = fileNameFromUri(uri);
  const lower = prep.displayName.toLowerCase();
  const isZip = lower.endsWith('.zip');
  const isMd = lower.endsWith('.md');
  if (!isZip && !isMd) {
    prep.fatalError = '只支持 .zip 或 .md 格式的题库文件（当前文件：' + prep.displayName + '）';
    return prep;
  }
  prep.stageDir = join(AppEnv.cacheDir, 'import_' + Date.now());
  try {
    fs.mkdirSync(prep.stageDir, true);
    const srcCopy = join(prep.stageDir, isZip ? 'source.zip' : 'source.md');
    let opened = false;
    const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    opened = true;
    try {
      fs.copyFileSync(file.fd, srcCopy);
    } finally {
      if (opened) {
        fs.closeSync(file.fd);
      }
    }

    if (isMd) {
      const text = fs.readTextSync(srcCopy, { encoding: 'utf-8' });
      prep.parsed = parseBank(text, null);
      prep.assetSourceDir = null;
      return prep;
    }

    const extractedDir = join(prep.stageDir, 'extracted');
    fs.mkdirSync(extractedDir, true);
    await zlib.decompressFile(srcCopy, extractedDir);
    const files: string[] = [];
    const sizeBox: number[] = [0];
    listDirRecursive(extractedDir, '', files, sizeBox);
    const MAX_BYTES = 256 * 1024 * 1024;
    if (sizeBox[0] > MAX_BYTES) {
      prep.fatalError = '压缩包解压后超过 256 MB 限制';
      return prep;
    }
    const mdFiles: string[] = [];
    for (const rel of files) {
      const base = baseNameOf(rel).toLowerCase();
      if (base.endsWith('.md') && !base.startsWith('._')) {
        mdFiles.push(rel);
      }
    }
    if (mdFiles.length === 0) {
      prep.fatalError = '压缩包里没有找到 .md 题库文件（应恰好包含 1 个 .md，图片放在 images/ 中）';
      return prep;
    }
    if (mdFiles.length > 1) {
      prep.fatalError = '压缩包里需要恰好 1 个 .md 题库文件，实际找到 ' + mdFiles.length + ' 个';
      return prep;
    }
    const mdRel = mdFiles[0];
    const mdPath = join(extractedDir, mdRel);
    const mdDirRel = parentDirOf(mdRel);
    const mdDir = mdDirRel === mdRel ? extractedDir : join(extractedDir, mdDirRel);
    const text = fs.readTextSync(mdPath, { encoding: 'utf-8' });
    prep.assetSourceDir = mdDir;
    prep.parsed = parseBank(text, mdDir);
    return prep;
  } catch (e) {
    const err = e as Error;
    prep.fatalError = '读取题库失败：' + (err.message.length > 0 ? err.message : '文件无法解压或已损坏');
    prep.parsed = null;
    return prep;
  }
}

export function cleanupPrepared(prep: PreparedImport | null): void {
  if (prep === null) {
    return;
  }
  if (prep.stageDir.length > 0) {
    removeDirRecursive(prep.stageDir);
    prep.stageDir = '';
  }
}
