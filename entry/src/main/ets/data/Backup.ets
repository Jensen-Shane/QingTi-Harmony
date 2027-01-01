import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { AppEnv } from './AppEnv';
import { Db, copyDirRecursive, removeDirRecursive } from './Db';
import { Settings } from './Settings';
import { clearImageCache } from '../render/ImageStore';

interface BackupBank {
  id: number;
  name: string;
  asset_dir: string;
  created_at: number;
  updated_at: number;
}

interface BackupChapter {
  id: number;
  bank_id: number;
  title: string;
  ord: number;
}

interface BackupQuestion {
  bank_id: number;
  qid: string;
  chapter_id: number;
  ord: number;
  type: string;
  stem: string;
  options_json: string;
  answer_json: string;
  explanation: string;
  points: number;
}

interface BackupQState {
  bank_id: number;
  qid: string;
  wrong: number;
  corrected: number;
  favorite: number;
  attempts: number;
  corrects: number;
  last_result: string | null;
  updated_at: number;
}

interface BackupAttempt {
  id: number;
  bank_id: number;
  qid: string;
  ts: number;
  result: number;
  mode: string;
}

interface BackupKv {
  k: string;
  v: string;
}

interface BackupRoot {
  version: number;
  exportedAt: number;
  banks: BackupBank[];
  chapters: BackupChapter[];
  questions: BackupQuestion[];
  qstate: BackupQState[];
  attempts: BackupAttempt[];
  kv: BackupKv[];
}

function joinPath(a: string, b: string): string {
  if (a.endsWith('/')) {
    return a + b;
  }
  return a + '/' + b;
}

function listFilesRecursive(dir: string, rel: string, out: string[], sizeBox: number[]): void {
  let names: string[] = [];
  try {
    names = fs.listFileSync(dir);
  } catch (e) {
    return;
  }
  for (const name of names) {
    const full = joinPath(dir, name);
    const relPath = rel.length === 0 ? name : rel + '/' + name;
    const st = fs.statSync(full);
    if (st.isDirectory()) {
      listFilesRecursive(full, relPath, out, sizeBox);
    } else if (st.isFile()) {
      sizeBox[0] += st.size;
      out.push(relPath);
    }
  }
}

function readTextFile(path: string): string {
  return fs.readTextSync(path, { encoding: 'utf-8' });
}

function writeTextFile(path: string, text: string): void {
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, text);
  } finally {
    fs.closeSync(file.fd);
  }
}

function readBackupData(): BackupRoot {
  const store = Db.s();
  const root: BackupRoot = {
    version: 1,
    exportedAt: Date.now(),
    banks: [],
    chapters: [],
    questions: [],
    qstate: [],
    attempts: [],
    kv: []
  };

  const rsBanks = store.querySqlSync('SELECT id,name,asset_dir,created_at,updated_at FROM banks ORDER BY id');
  try {
    while (rsBanks.goToNextRow()) {
      root.banks.push({
        id: rsBanks.getLong(0),
        name: rsBanks.getString(1),
        asset_dir: rsBanks.getString(2),
        created_at: rsBanks.getLong(3),
        updated_at: rsBanks.getLong(4)
      });
    }
  } finally {
    rsBanks.close();
  }

  const rsChapters = store.querySqlSync('SELECT id,bank_id,title,ord FROM chapters ORDER BY id');
  try {
    while (rsChapters.goToNextRow()) {
      root.chapters.push({
        id: rsChapters.getLong(0),
        bank_id: rsChapters.getLong(1),
        title: rsChapters.getString(2),
        ord: rsChapters.getLong(3)
      });
    }
  } finally {
    rsChapters.close();
  }

  const rsQuestions = store.querySqlSync(
    'SELECT bank_id,qid,chapter_id,ord,type,stem,options_json,answer_json,explanation,points FROM questions');
  try {
    while (rsQuestions.goToNextRow()) {
      root.questions.push({
        bank_id: rsQuestions.getLong(0),
        qid: rsQuestions.getString(1),
        chapter_id: rsQuestions.getLong(2),
        ord: rsQuestions.getLong(3),
        type: rsQuestions.getString(4),
        stem: rsQuestions.getString(5),
        options_json: rsQuestions.getString(6),
        answer_json: rsQuestions.getString(7),
        explanation: rsQuestions.getString(8),
        points: rsQuestions.getDouble(9)
      });
    }
  } finally {
    rsQuestions.close();
  }

  const rsState = store.querySqlSync(
    'SELECT bank_id,qid,wrong,corrected,favorite,attempts,corrects,last_result,updated_at FROM qstate');
  try {
    while (rsState.goToNextRow()) {
      let lr: string | null = null;
      if (!rsState.isColumnNull(7)) {
        lr = rsState.getString(7);
      }
      root.qstate.push({
        bank_id: rsState.getLong(0),
        qid: rsState.getString(1),
        wrong: rsState.getLong(2),
        corrected: rsState.getLong(3),
        favorite: rsState.getLong(4),
        attempts: rsState.getLong(5),
        corrects: rsState.getDouble(6),
        last_result: lr,
        updated_at: rsState.getLong(8)
      });
    }
  } finally {
    rsState.close();
  }

  const rsAttempts = store.querySqlSync('SELECT id,bank_id,qid,ts,result,mode FROM attempts ORDER BY id');
  try {
    while (rsAttempts.goToNextRow()) {
      root.attempts.push({
        id: rsAttempts.getLong(0),
        bank_id: rsAttempts.getLong(1),
        qid: rsAttempts.getString(2),
        ts: rsAttempts.getLong(3),
        result: rsAttempts.getDouble(4),
        mode: rsAttempts.getString(5)
      });
    }
  } finally {
    rsAttempts.close();
  }

  const rsKv = store.querySqlSync('SELECT k,v FROM kv');
  try {
    while (rsKv.goToNextRow()) {
      root.kv.push({
        k: rsKv.getString(0),
        v: rsKv.getString(1)
      });
    }
  } finally {
    rsKv.close();
  }
  return root;
}

/** 导出备份到用户通过文件选择器指定的 URI。zip 根为 data.json 与 banks/，与 Android 版完全兼容。 */
export async function exportBackup(destUri: string): Promise<void> {
  const stamp = Date.now();
  const stageDir = joinPath(AppEnv.cacheDir, 'backup_export_' + stamp);
  const zipPath = joinPath(AppEnv.cacheDir, 'backup_export_' + stamp + '.zip');
  try {
    fs.mkdirSync(stageDir, true);
    const bankStage = joinPath(stageDir, 'banks');
    fs.mkdirSync(bankStage, true);
    const json = JSON.stringify(readBackupData());
    writeTextFile(joinPath(stageDir, 'data.json'), json);
    const srcBanks = joinPath(AppEnv.filesDir, 'banks');
    if (fs.accessSync(srcBanks)) {
      copyDirRecursive(srcBanks, bankStage, false);
    }
    await zlib.compressFile(stageDir, zipPath, {
      level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
    });
    const out = fs.openSync(destUri, fs.OpenMode.READ_WRITE);
    try {
      fs.copyFileSync(zipPath, out.fd);
    } finally {
      fs.closeSync(out.fd);
    }
  } finally {
    removeDirRecursive(stageDir);
    try {
      if (fs.accessSync(zipPath)) {
        fs.unlinkSync(zipPath);
      }
    } catch (e) {
      // 忽略临时压缩包清理失败
    }
  }
}

function parseBackupRoot(text: string): BackupRoot {
  let root: BackupRoot;
  try {
    root = JSON.parse(text) as BackupRoot;
  } catch (e) {
    throw new Error('备份文件 data.json 不是有效的 JSON');
  }
  if (root === null || root === undefined || root.version !== 1) {
    throw new Error('不支持的备份版本');
  }
  if (!Array.isArray(root.banks)) {
    root.banks = [];
  }
  if (!Array.isArray(root.chapters)) {
    root.chapters = [];
  }
  if (!Array.isArray(root.questions)) {
    root.questions = [];
  }
  if (!Array.isArray(root.qstate)) {
    root.qstate = [];
  }
  if (!Array.isArray(root.attempts)) {
    root.attempts = [];
  }
  if (!Array.isArray(root.kv)) {
    root.kv = [];
  }
  return root;
}

function insertAll(root: BackupRoot): void {
  const store = Db.s();
  store.beginTransaction();
  try {
    store.executeSync('DELETE FROM attempts');
    store.executeSync('DELETE FROM qstate');
    store.executeSync('DELETE FROM questions');
    store.executeSync('DELETE FROM chapters');
    store.executeSync('DELETE FROM banks');
    store.executeSync('DELETE FROM kv');

    for (let i = 0; i < root.banks.length; i++) {
      const b = root.banks[i];
      store.executeSync(
        'INSERT INTO banks(id,name,asset_dir,created_at,updated_at) VALUES(?,?,?,?,?)',
        [b.id, b.name, b.asset_dir, b.created_at, b.updated_at]);
    }
    for (let i = 0; i < root.chapters.length; i++) {
      const c = root.chapters[i];
      store.executeSync('INSERT INTO chapters(id,bank_id,title,ord) VALUES(?,?,?,?)',
        [c.id, c.bank_id, c.title, c.ord]);
    }
    for (let i = 0; i < root.questions.length; i++) {
      const q = root.questions[i];
      store.executeSync(
        'INSERT INTO questions(bank_id,qid,chapter_id,ord,type,stem,options_json,answer_json,explanation,points) ' +
        'VALUES(?,?,?,?,?,?,?,?,?,?)',
        [q.bank_id, q.qid, q.chapter_id, q.ord, q.type, q.stem, q.options_json, q.answer_json, q.explanation, q.points]);
    }
    for (let i = 0; i < root.qstate.length; i++) {
      const s = root.qstate[i];
      const lr: string | null = s.last_result === undefined ? null : s.last_result;
      store.executeSync(
        'INSERT INTO qstate(bank_id,qid,wrong,corrected,favorite,attempts,corrects,last_result,updated_at) ' +
        'VALUES(?,?,?,?,?,?,?,?,?)',
        [s.bank_id, s.qid, s.wrong, s.corrected, s.favorite, s.attempts, s.corrects, lr, s.updated_at]);
    }
    for (let i = 0; i < root.attempts.length; i++) {
      const a = root.attempts[i];
      store.executeSync('INSERT INTO attempts(id,bank_id,qid,ts,result,mode) VALUES(?,?,?,?,?,?)',
        [a.id, a.bank_id, a.qid, a.ts, a.result, a.mode]);
    }
    for (let i = 0; i < root.kv.length; i++) {
      const k = root.kv[i];
      store.executeSync('INSERT OR REPLACE INTO kv(k,v) VALUES(?,?)', [k.k, k.v]);
    }
    store.commit();
  } catch (e) {
    try {
      store.rollBack();
    } catch (rollbackErr) {
      // 忽略回滚异常
    }
    throw e as Error;
  }
}

/** 从用户选择的备份 zip 整体恢复，返回导入摘要。 */
export async function importBackup(srcUri: string): Promise<string> {
  const stamp = Date.now();
  const stageDir = joinPath(AppEnv.cacheDir, 'backup_import_' + stamp);
  const zipPath = joinPath(stageDir, 'source.zip');
  const extractDir = joinPath(stageDir, 'extracted');
  try {
    fs.mkdirSync(extractDir, true);
    const file = fs.openSync(srcUri, fs.OpenMode.READ_ONLY);
    try {
      fs.copyFileSync(file.fd, zipPath);
    } finally {
      fs.closeSync(file.fd);
    }
    try {
      await zlib.decompressFile(zipPath, extractDir);
    } catch (e) {
      throw new Error('备份文件无法解压，可能不是有效的 zip 备份');
    }
    const files: string[] = [];
    const sizeBox: number[] = [0];
    listFilesRecursive(extractDir, '', files, sizeBox);
    if (sizeBox[0] > 512 * 1024 * 1024) {
      throw new Error('备份包过大');
    }
    let dataRel = '';
    for (let i = 0; i < files.length; i++) {
      const rel = files[i];
      const lower = rel.toLowerCase();
      if (lower === 'data.json' || lower.endsWith('/data.json')) {
        if (dataRel.length === 0 || rel.length < dataRel.length) {
          dataRel = rel;
        }
      }
    }
    if (dataRel.length === 0) {
      throw new Error('备份包里缺少 data.json');
    }
    const slash = dataRel.lastIndexOf('/');
    const rootDir = slash >= 0 ? joinPath(extractDir, dataRel.substring(0, slash)) : extractDir;
    const root = parseBackupRoot(readTextFile(joinPath(extractDir, dataRel)));
    insertAll(root);

    const srcBanks = joinPath(rootDir, 'banks');
    const dstBanks = joinPath(AppEnv.filesDir, 'banks');
    removeDirRecursive(dstBanks);
    if (fs.accessSync(srcBanks)) {
      copyDirRecursive(srcBanks, dstBanks, false);
    } else {
      fs.mkdirSync(dstBanks, true);
    }
    clearImageCache();
    try {
      Settings.load();
      Settings.applyFontScale();
      Settings.applySystemColorMode();
    } catch (e) {
      // 设置重新加载失败不影响数据恢复结果
    }
    return '已恢复 ' + root.banks.length + ' 个题库、' + root.questions.length + ' 道题';
  } finally {
    removeDirRecursive(stageDir);
  }
}
