import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  BankSummary, ChapterSummary, Question, QState, QType, encodeAnswer, encodeOptions, qtypeFromName
} from './Models';
import { AppEnv } from './AppEnv';
import { assetDirForName } from '../util/Sha1';
import { ParsedBank, ParsedQuestion } from '../importer/BankParser';

export class SaveResult {
  bankId: number = 0;
  name: string = '';
  created: boolean = false;
  inserted: number = 0;
  updated: number = 0;
  removed: number = 0;
  questions: number = 0;

  constructor(bankId: number, name: string, created: boolean, inserted: number, updated: number,
    removed: number, questions: number) {
    this.bankId = bankId;
    this.name = name;
    this.created = created;
    this.inserted = inserted;
    this.updated = updated;
    this.removed = removed;
    this.questions = questions;
  }
}

function joinPath(a: string, b: string): string {
  if (a.endsWith('/')) {
    return a + b;
  }
  return a + '/' + b;
}

export function removeDirRecursive(path: string): void {
  try {
    if (!fs.accessSync(path)) {
      return;
    }
    const st = fs.statSync(path);
    if (!st.isDirectory()) {
      fs.unlinkSync(path);
      return;
    }
    const names = fs.listFileSync(path);
    for (const name of names) {
      removeDirRecursive(joinPath(path, name));
    }
    fs.rmdirSync(path);
  } catch (e) {
    // 清理失败不影响主流程
  }
}

export function copyDirRecursive(srcDir: string, destDir: string, skipMd: boolean): void {
  if (!fs.accessSync(destDir)) {
    fs.mkdirSync(destDir, true);
  }
  const names = fs.listFileSync(srcDir);
  for (const name of names) {
    const src = joinPath(srcDir, name);
    const dest = joinPath(destDir, name);
    const st = fs.statSync(src);
    if (st.isDirectory()) {
      copyDirRecursive(src, dest, skipMd);
    } else if (st.isFile()) {
      if (skipMd && name.toLowerCase().endsWith('.md')) {
        continue;
      }
      fs.copyFileSync(src, dest);
    }
  }
}

export class Db {
  private static store: relationalStore.RdbStore | null = null;
  private static readonly DB_VERSION = 1;

  static init(context: common.UIAbilityContext): void {
    if (Db.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'qingti.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store = relationalStore.getRdbStoreSync(context, config);
    // 只在首次安装或升级时建表，冷启动不再重复执行 10 条 DDL
    if (store.version < Db.DB_VERSION) {
      store.executeSync('CREATE TABLE IF NOT EXISTS banks(' +
        'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE, asset_dir TEXT, ' +
        'created_at INTEGER, updated_at INTEGER)');
      store.executeSync('CREATE TABLE IF NOT EXISTS chapters(' +
        'id INTEGER PRIMARY KEY AUTOINCREMENT, bank_id INTEGER, title TEXT, ord INTEGER DEFAULT 0, ' +
        'UNIQUE(bank_id, title))');
      store.executeSync('CREATE TABLE IF NOT EXISTS questions(' +
        'bank_id INTEGER, qid TEXT, chapter_id INTEGER, ord INTEGER, type TEXT, stem TEXT, ' +
        'options_json TEXT, answer_json TEXT, explanation TEXT, points REAL, PRIMARY KEY(bank_id, qid))');
      store.executeSync('CREATE TABLE IF NOT EXISTS qstate(' +
        'bank_id INTEGER, qid TEXT, wrong INTEGER DEFAULT 0, corrected INTEGER DEFAULT 0, ' +
        'favorite INTEGER DEFAULT 0, attempts INTEGER DEFAULT 0, corrects REAL DEFAULT 0, ' +
        'last_result TEXT, updated_at INTEGER DEFAULT 0, PRIMARY KEY(bank_id, qid))');
      store.executeSync('CREATE TABLE IF NOT EXISTS attempts(' +
        'id INTEGER PRIMARY KEY AUTOINCREMENT, bank_id INTEGER, qid TEXT, ts INTEGER, ' +
        'result REAL, mode TEXT)');
      store.executeSync('CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT)');
      store.executeSync('CREATE INDEX IF NOT EXISTS idx_q_bank_ch ON questions(bank_id, chapter_id, ord)');
      store.executeSync('CREATE INDEX IF NOT EXISTS idx_state_bank ON qstate(bank_id, wrong, favorite)');
      store.executeSync('CREATE INDEX IF NOT EXISTS idx_attempt_q ON attempts(bank_id, qid)');
      store.executeSync('CREATE INDEX IF NOT EXISTS idx_attempt_ts ON attempts(ts)');
      store.version = Db.DB_VERSION;
    }
    Db.store = store;
  }

  static s(): relationalStore.RdbStore {
    if (Db.store === null) {
      throw new Error('数据库尚未初始化');
    }
    return Db.store;
  }

  static listBanks(): BankSummary[] {
    const store = Db.s();
    const sql = 'SELECT b.id, b.name, b.asset_dir, ' +
      '(SELECT COUNT(*) FROM chapters c WHERE c.bank_id=b.id) AS chapters, ' +
      '(SELECT COUNT(*) FROM questions q WHERE q.bank_id=b.id) AS questions, ' +
      '(SELECT COUNT(*) FROM qstate s WHERE s.bank_id=b.id AND s.wrong=1) AS wrong_active, ' +
      '(SELECT COUNT(*) FROM qstate s WHERE s.bank_id=b.id AND s.favorite=1) AS favorites, ' +
      '(SELECT COALESCE(SUM(s.attempts),0) FROM qstate s WHERE s.bank_id=b.id) AS attempts, ' +
      '(SELECT COALESCE(SUM(s.corrects),0) FROM qstate s WHERE s.bank_id=b.id) AS corrects ' +
      'FROM banks b ORDER BY b.created_at ASC, b.id ASC';
    const rs = store.querySqlSync(sql);
    const out: BankSummary[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(Db.readBankRow(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  private static readBankRow(rs: relationalStore.ResultSet): BankSummary {
    return new BankSummary(
      rs.getLong(rs.getColumnIndex('id')),
      rs.getString(rs.getColumnIndex('name')),
      rs.getString(rs.getColumnIndex('asset_dir')),
      rs.getLong(rs.getColumnIndex('chapters')),
      rs.getLong(rs.getColumnIndex('questions')),
      rs.getLong(rs.getColumnIndex('wrong_active')),
      rs.getLong(rs.getColumnIndex('favorites')),
      rs.getLong(rs.getColumnIndex('attempts')),
      rs.getDouble(rs.getColumnIndex('corrects'))
    );
  }

  static getBank(bankId: number): BankSummary | null {
    const store = Db.s();
    const sql = 'SELECT b.id, b.name, b.asset_dir, ' +
      '(SELECT COUNT(*) FROM chapters c WHERE c.bank_id=b.id) AS chapters, ' +
      '(SELECT COUNT(*) FROM questions q WHERE q.bank_id=b.id) AS questions, ' +
      '(SELECT COUNT(*) FROM qstate s WHERE s.bank_id=b.id AND s.wrong=1) AS wrong_active, ' +
      '(SELECT COUNT(*) FROM qstate s WHERE s.bank_id=b.id AND s.favorite=1) AS favorites, ' +
      '(SELECT COALESCE(SUM(s.attempts),0) FROM qstate s WHERE s.bank_id=b.id) AS attempts, ' +
      '(SELECT COALESCE(SUM(s.corrects),0) FROM qstate s WHERE s.bank_id=b.id) AS corrects ' +
      'FROM banks b WHERE b.id=?';
    const rs = store.querySqlSync(sql, [bankId]);
    try {
      if (rs.goToNextRow()) {
        return Db.readBankRow(rs);
      }
    } finally {
      rs.close();
    }
    return null;
  }

  static getBankByName(name: string): BankSummary | null {
    const store = Db.s();
    const rs = store.querySqlSync('SELECT id FROM banks WHERE name=?', [name]);
    let id = 0;
    try {
      if (rs.goToNextRow()) {
        id = rs.getLong(0);
      }
    } finally {
      rs.close();
    }
    if (id === 0) {
      return null;
    }
    return Db.getBank(id);
  }

  static listChapters(bankId: number): ChapterSummary[] {
    const store = Db.s();
    const sql = 'SELECT c.id, c.bank_id, c.title, c.ord, ' +
      '(SELECT COUNT(*) FROM questions q WHERE q.bank_id=c.bank_id AND q.chapter_id=c.id) AS qn, ' +
      '(SELECT COALESCE(SUM(s.attempts),0) FROM questions q JOIN qstate s ON s.bank_id=q.bank_id AND s.qid=q.qid ' +
      ' WHERE q.bank_id=c.bank_id AND q.chapter_id=c.id) AS att, ' +
      '(SELECT COALESCE(SUM(s.corrects),0) FROM questions q JOIN qstate s ON s.bank_id=q.bank_id AND s.qid=q.qid ' +
      ' WHERE q.bank_id=c.bank_id AND q.chapter_id=c.id) AS cor ' +
      'FROM chapters c WHERE c.bank_id=? ORDER BY c.ord ASC, c.id ASC';
    const rs = store.querySqlSync(sql, [bankId]);
    const out: ChapterSummary[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(new ChapterSummary(
          rs.getLong(rs.getColumnIndex('id')),
          rs.getLong(rs.getColumnIndex('bank_id')),
          rs.getString(rs.getColumnIndex('title')),
          rs.getLong(rs.getColumnIndex('ord')),
          rs.getLong(rs.getColumnIndex('qn')),
          rs.getLong(rs.getColumnIndex('att')),
          rs.getDouble(rs.getColumnIndex('cor'))
        ));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  private static readQuestionRow(rs: relationalStore.ResultSet): Question {
    const typeStr = rs.getString(rs.getColumnIndex('type'));
    const type: QType = qtypeFromName(typeStr);
    return Question.decode(
      rs.getLong(rs.getColumnIndex('bank_id')),
      rs.getString(rs.getColumnIndex('qid')),
      rs.getLong(rs.getColumnIndex('chapter_id')),
      rs.isColumnNull(rs.getColumnIndex('chapter_title')) ? '' : rs.getString(rs.getColumnIndex('chapter_title')),
      rs.getLong(rs.getColumnIndex('ord')),
      type,
      rs.getString(rs.getColumnIndex('stem')),
      rs.getString(rs.getColumnIndex('options_json')),
      rs.getString(rs.getColumnIndex('answer_json')),
      rs.isColumnNull(rs.getColumnIndex('explanation')) ? '' : rs.getString(rs.getColumnIndex('explanation')),
      rs.getDouble(rs.getColumnIndex('points'))
    );
  }

  private static questionSelectSql(): string {
    return 'SELECT q.bank_id, q.qid, q.chapter_id, c.title AS chapter_title, q.ord, q.type, ' +
      'q.stem, q.options_json, q.answer_json, q.explanation, q.points ' +
      'FROM questions q LEFT JOIN chapters c ON c.id=q.chapter_id AND c.bank_id=q.bank_id ';
  }

  static questionsOfChapter(bankId: number, chapterId: number): Question[] {
    const store = Db.s();
    const sql = Db.questionSelectSql() +
      'WHERE q.bank_id=? AND q.chapter_id=? ORDER BY q.ord ASC, q.qid ASC';
    const rs = store.querySqlSync(sql, [bankId, chapterId]);
    const out: Question[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(Db.readQuestionRow(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static allQuestions(bankId: number): Question[] {
    const store = Db.s();
    const sql = Db.questionSelectSql() +
      'WHERE q.bank_id=? ORDER BY c.ord ASC, q.ord ASC, q.qid ASC';
    const rs = store.querySqlSync(sql, [bankId]);
    const out: Question[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(Db.readQuestionRow(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static wrongQuestions(bankId: number): Question[] {
    const store = Db.s();
    const sql = Db.questionSelectSql() +
      'JOIN qstate s ON s.bank_id=q.bank_id AND s.qid=q.qid ' +
      'WHERE q.bank_id=? AND s.wrong=1 ORDER BY s.updated_at DESC, c.ord ASC, q.ord ASC';
    const rs = store.querySqlSync(sql, [bankId]);
    const out: Question[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(Db.readQuestionRow(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static favoriteQuestions(bankId: number): Question[] {
    const store = Db.s();
    const sql = Db.questionSelectSql() +
      'JOIN qstate s ON s.bank_id=q.bank_id AND s.qid=q.qid ' +
      'WHERE q.bank_id=? AND s.favorite=1 ORDER BY s.updated_at DESC, c.ord ASC, q.ord ASC';
    const rs = store.querySqlSync(sql, [bankId]);
    const out: Question[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(Db.readQuestionRow(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static getState(bankId: number, qid: string): QState | null {
    const rs = Db.s().querySqlSync(
      'SELECT wrong, corrected, favorite, attempts, corrects, last_result FROM qstate WHERE bank_id=? AND qid=?',
      [bankId, qid]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      const wi = rs.getColumnIndex('wrong');
      const ci = rs.getColumnIndex('corrected');
      const fi = rs.getColumnIndex('favorite');
      const ai = rs.getColumnIndex('attempts');
      const coi = rs.getColumnIndex('corrects');
      const li = rs.getColumnIndex('last_result');
      const last: string | null = rs.isColumnNull(li) ? null : rs.getString(li);
      return new QState(rs.getLong(wi) !== 0, rs.getLong(ci) !== 0, rs.getLong(fi) !== 0,
        rs.getLong(ai), rs.getDouble(coi), last);
    } finally {
      rs.close();
    }
  }

  static favoriteQids(bankId: number): Set<string> {
    const rs = Db.s().querySqlSync('SELECT qid FROM qstate WHERE bank_id=? AND favorite=1', [bankId]);
    const out = new Set<string>();
    try {
      while (rs.goToNextRow()) {
        out.add(rs.getString(0));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static wrongQids(bankId: number): Set<string> {
    const rs = Db.s().querySqlSync('SELECT qid FROM qstate WHERE bank_id=? AND wrong=1', [bankId]);
    const out = new Set<string>();
    try {
      while (rs.goToNextRow()) {
        out.add(rs.getString(0));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  static toggleFavorite(bankId: number, qid: string): boolean {
    const store = Db.s();
    const old = Db.getState(bankId, qid);
    const cur = old !== null && old.favorite;
    const next = !cur;
    const now = Date.now();
    if (old === null) {
      store.executeSync('INSERT INTO qstate(bank_id,qid,favorite,updated_at) VALUES(?,?,?,?)',
        [bankId, qid, next ? 1 : 0, now]);
    } else {
      store.executeSync('UPDATE qstate SET favorite=?, updated_at=? WHERE bank_id=? AND qid=?',
        [next ? 1 : 0, now, bankId, qid]);
    }
    return next;
  }

  static removeWrong(bankId: number, qid: string): void {
    Db.s().executeSync(
      'UPDATE qstate SET wrong=0, corrected=0, updated_at=? WHERE bank_id=? AND qid=?',
      [Date.now(), bankId, qid]);
  }

  static recordAttempt(bankId: number, qid: string, result: string, mode: string,
    autoRemoveWrong: boolean): void {
    const store = Db.s();
    const now = Date.now();
    const old = Db.getState(bankId, qid);
    let wrong = old !== null ? old.wrong : false;
    let corrected = old !== null ? old.corrected : false;
    const favorite = old !== null ? old.favorite : false;
    const attempts = (old !== null ? old.attempts : 0) + 1;
    let score = 0.0;
    if (result === 'correct') {
      score = 1.0;
    } else if (result === 'half') {
      score = 0.5;
    }
    let corrects = (old !== null ? old.corrects : 0.0) + score;
    if (result === 'wrong' || result === 'leak') {
      wrong = true;
      corrected = false;
    } else if (result === 'correct' && wrong) {
      if (autoRemoveWrong) {
        wrong = false;
        corrected = false;
      } else {
        corrected = true;
      }
    }
    store.beginTransaction();
    try {
      store.executeSync(
        'INSERT INTO qstate(bank_id,qid,wrong,corrected,favorite,attempts,corrects,last_result,updated_at) ' +
        'VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(bank_id,qid) DO UPDATE SET wrong=excluded.wrong, ' +
        'corrected=excluded.corrected, favorite=excluded.favorite, attempts=excluded.attempts, ' +
        'corrects=excluded.corrects, last_result=excluded.last_result, updated_at=excluded.updated_at',
        [bankId, qid, wrong ? 1 : 0, corrected ? 1 : 0, favorite ? 1 : 0, attempts, corrects, result, now]);
      store.executeSync('INSERT INTO attempts(bank_id,qid,ts,result,mode) VALUES(?,?,?,?,?)',
        [bankId, qid, now, score, mode]);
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

  static overrideCorrect(bankId: number, qid: string, autoRemoveWrong: boolean): void {
    const store = Db.s();
    const old = Db.getState(bankId, qid);
    if (old === null) {
      return;
    }
    store.beginTransaction();
    try {
      let wrong = old.wrong;
      let corrected = old.corrected;
      let corrects = old.corrects;
      let lastId = 0;
      let lastScore = 0.0;
      const rs = store.querySqlSync(
        'SELECT id, result FROM attempts WHERE bank_id=? AND qid=? ORDER BY id DESC LIMIT 1', [bankId, qid]);
      try {
        if (rs.goToNextRow()) {
          lastId = rs.getLong(0);
          lastScore = rs.getDouble(1);
        }
      } finally {
        rs.close();
      }
      if (lastId > 0) {
        corrects += 1.0 - lastScore;
        store.executeSync('UPDATE attempts SET result=1.0 WHERE id=?', [lastId]);
      }
      if (wrong) {
        if (autoRemoveWrong) {
          wrong = false;
          corrected = false;
        } else {
          corrected = true;
        }
      }
      store.executeSync(
        'UPDATE qstate SET wrong=?, corrected=?, corrects=?, last_result=?, updated_at=? WHERE bank_id=? AND qid=?',
        [wrong ? 1 : 0, corrected ? 1 : 0, corrects, 'correct', Date.now(), bankId, qid]);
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

  static getKv(key: string): string | null {
    const rs = Db.s().querySqlSync('SELECT v FROM kv WHERE k=?', [key]);
    try {
      if (rs.goToNextRow()) {
        return rs.getString(0);
      }
    } finally {
      rs.close();
    }
    return null;
  }

  static getKvs(keys: string[]): Map<string, string> {
    const map = new Map<string, string>();
    if (keys.length === 0) {
      return map;
    }
    let placeholders = '?';
    for (let i = 1; i < keys.length; i++) {
      placeholders += ',?';
    }
    const rs = Db.s().querySqlSync('SELECT k,v FROM kv WHERE k IN (' + placeholders + ')', keys);
    try {
      while (rs.goToNextRow()) {
        map.set(rs.getString(0), rs.getString(1));
      }
    } finally {
      rs.close();
    }
    return map;
  }

  /** 删除题库及其题目、错题、收藏、作答记录、续答进度和图片资源。 */
  static deleteBank(bankId: number): boolean {
    const store = Db.s();
    const bank = Db.getBank(bankId);
    if (bank === null) {
      return false;
    }
    let assetDir = '';
    const rs = store.querySqlSync('SELECT asset_dir FROM banks WHERE id=?', [bankId]);
    try {
      if (rs.goToNextRow()) {
        assetDir = rs.getString(0);
      }
    } finally {
      rs.close();
    }
    store.beginTransaction();
    try {
      store.executeSync('DELETE FROM attempts WHERE bank_id=?', [bankId]);
      store.executeSync('DELETE FROM qstate WHERE bank_id=?', [bankId]);
      store.executeSync('DELETE FROM questions WHERE bank_id=?', [bankId]);
      store.executeSync('DELETE FROM chapters WHERE bank_id=?', [bankId]);
      store.executeSync('DELETE FROM kv WHERE k LIKE ?', ['resume_' + bankId + '_%']);
      store.executeSync('DELETE FROM banks WHERE id=?', [bankId]);
      store.commit();
    } catch (e) {
      try {
        store.rollBack();
      } catch (rollbackErr) {
        // 忽略回滚异常
      }
      throw e as Error;
    }
    if (assetDir.length > 0) {
      removeDirRecursive(AppEnv.filesDir + '/banks/' + assetDir);
    }
    return true;
  }

  static putKv(key: string, value: string): void {
    Db.s().executeSync('INSERT OR REPLACE INTO kv(k,v) VALUES(?,?)', [key, value]);
  }

  static deleteKv(key: string): void {
    Db.s().executeSync('DELETE FROM kv WHERE k=?', [key]);
  }

  static attemptsSince(startTs: number): number[] {
    const out: number[] = [];
    const rs = Db.s().querySqlSync('SELECT ts FROM attempts WHERE ts>=? ORDER BY ts ASC', [startTs]);
    try {
      while (rs.goToNextRow()) {
        out.push(rs.getLong(0));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  private static findChapterId(store: relationalStore.RdbStore, bankId: number, title: string): number {
    const rs = store.querySqlSync('SELECT id FROM chapters WHERE bank_id=? AND title=?', [bankId, title]);
    try {
      if (rs.goToNextRow()) {
        return rs.getLong(0);
      }
    } finally {
      rs.close();
    }
    return 0;
  }

  private static questionSig(chapterId: number, ord: number, type: QType, stem: string,
    optionsJson: string, answerJson: string, explanation: string, points: number): string {
    return chapterId + '\u0001' + ord + '\u0001' + String(type) + '\u0001' + stem + '\u0001' +
      optionsJson + '\u0001' + answerJson + '\u0001' + explanation + '\u0001' + points.toString();
  }

  private static readQuestionSigs(store: relationalStore.RdbStore, bankId: number): Map<string, string> {
    const rs = store.querySqlSync('SELECT qid, chapter_id, ord, type, stem, options_json, answer_json, ' +
      'explanation, points FROM questions WHERE bank_id=?', [bankId]);
    const map = new Map<string, string>();
    try {
      while (rs.goToNextRow()) {
        const qid = rs.getString(rs.getColumnIndex('qid'));
        const sig = Db.questionSig(
          rs.getLong(rs.getColumnIndex('chapter_id')),
          rs.getLong(rs.getColumnIndex('ord')),
          qtypeFromName(rs.getString(rs.getColumnIndex('type'))),
          rs.getString(rs.getColumnIndex('stem')),
          rs.getString(rs.getColumnIndex('options_json')),
          rs.getString(rs.getColumnIndex('answer_json')),
          rs.getString(rs.getColumnIndex('explanation')),
          rs.getDouble(rs.getColumnIndex('points'))
        );
        map.set(qid, sig);
      }
    } finally {
      rs.close();
    }
    return map;
  }

  private static insertFreshQuestions(store: relationalStore.RdbStore, bankId: number,
    parsed: ParsedBank): void {
    for (let ci = 0; ci < parsed.chapters.length; ci++) {
      const ch = parsed.chapters[ci];
      const chBucket: relationalStore.ValuesBucket = {
        'bank_id': bankId,
        'title': ch.title,
        'ord': ci
      };
      const chapterId = store.insertSync('chapters', chBucket);
      for (let qi = 0; qi < ch.questions.length; qi++) {
        const q: ParsedQuestion = ch.questions[qi];
        const qBucket: relationalStore.ValuesBucket = {
          'bank_id': bankId,
          'qid': q.qid,
          'chapter_id': chapterId,
          'ord': qi,
          'type': String(q.type),
          'stem': q.stem,
          'options_json': encodeOptions(q.options),
          'answer_json': encodeAnswer(q.type, q.answerLetters, q.judgeAnswer, q.fillAnswers,
            q.referenceAnswer),
          'explanation': q.explanation,
          'points': q.points
        };
        store.insertSync('questions', qBucket);
      }
    }
  }

  static saveBank(parsed: ParsedBank, assetSourceDir: string | null, rebuild: boolean): SaveResult {
    const store = Db.s();
    const now = Date.now();
    const existing = Db.getBankByName(parsed.name);
    const totalNew = parsed.questionCount();
    let bankId = 0;
    let assetDir = existing !== null && existing.assetDir.length > 0 ? existing.assetDir :
      assetDirForName(parsed.name);
    let created = false;
    let inserted = 0;
    let updated = 0;
    let removed = 0;

    // 先准备资源目录（临时目录），数据库事务成功后再替换正式目录
    const banksRoot = joinPath(AppEnv.filesDir, 'banks');
    if (!fs.accessSync(banksRoot)) {
      fs.mkdirSync(banksRoot, true);
    }
    const tempAssets = joinPath(banksRoot, '.tmp_' + assetDir + '_' + now);
    const finalAssets = joinPath(banksRoot, assetDir);
    removeDirRecursive(tempAssets);
    try {
      if (assetSourceDir !== null) {
        copyDirRecursive(assetSourceDir, tempAssets, true);
      } else {
        fs.mkdirSync(tempAssets, true);
      }
    } catch (e) {
      removeDirRecursive(tempAssets);
      const err = e as Error;
      throw new Error('复制题库资源失败：' + err.message);
    }

    store.beginTransaction();
    try {
      if (existing === null) {
        created = true;
        const bucket: relationalStore.ValuesBucket = {
          'name': parsed.name,
          'asset_dir': assetDir,
          'created_at': now,
          'updated_at': now
        };
        bankId = store.insertSync('banks', bucket);
        if (bankId <= 0) {
          throw new Error('创建题库记录失败');
        }
        Db.insertFreshQuestions(store, bankId, parsed);
        inserted = totalNew;
      } else {
        bankId = existing.id;
        if (rebuild) {
          removed = existing.questions;
          inserted = totalNew;
          store.executeSync('DELETE FROM attempts WHERE bank_id=?', [bankId]);
          store.executeSync('DELETE FROM qstate WHERE bank_id=?', [bankId]);
          store.executeSync('DELETE FROM questions WHERE bank_id=?', [bankId]);
          store.executeSync('DELETE FROM chapters WHERE bank_id=?', [bankId]);
          store.executeSync('UPDATE banks SET asset_dir=?, updated_at=? WHERE id=?', [assetDir, now, bankId]);
          Db.insertFreshQuestions(store, bankId, parsed);
        } else {
          const oldSigs = Db.readQuestionSigs(store, bankId);
          const oldChRs = store.querySqlSync('SELECT id, title FROM chapters WHERE bank_id=?', [bankId]);
          const oldChapters: number[] = [];
          const oldTitles = new Map<number, string>();
          try {
            while (oldChRs.goToNextRow()) {
              const cid = oldChRs.getLong(0);
              oldChapters.push(cid);
              oldTitles.set(cid, oldChRs.getString(1));
            }
          } finally {
            oldChRs.close();
          }
          const chapterIds = new Map<string, number>();
          const newTitles = new Set<string>();
          for (let ci = 0; ci < parsed.chapters.length; ci++) {
            const ch = parsed.chapters[ci];
            newTitles.add(ch.title);
            let cid = Db.findChapterId(store, bankId, ch.title);
            if (cid === 0) {
              const b: relationalStore.ValuesBucket = {
                'bank_id': bankId,
                'title': ch.title,
                'ord': ci
              };
              cid = store.insertSync('chapters', b);
            } else {
              store.executeSync('UPDATE chapters SET ord=? WHERE id=?', [ci, cid]);
            }
            chapterIds.set(ch.title, cid);
          }

          const seen = new Set<string>();
          for (let ci = 0; ci < parsed.chapters.length; ci++) {
            const ch = parsed.chapters[ci];
            const cid = chapterIds.get(ch.title);
            const chapterId = cid === undefined ? 0 : cid;
            for (let qi = 0; qi < ch.questions.length; qi++) {
              const q: ParsedQuestion = ch.questions[qi];
              seen.add(q.qid);
              const optsJson = encodeOptions(q.options);
              const ansJson = encodeAnswer(q.type, q.answerLetters, q.judgeAnswer, q.fillAnswers,
                q.referenceAnswer);
              const sig = Db.questionSig(chapterId, qi, q.type, q.stem, optsJson, ansJson,
                q.explanation, q.points);
              const oldSig = oldSigs.get(q.qid);
              if (oldSig === undefined) {
                inserted++;
              } else if (oldSig !== sig) {
                updated++;
              }
              const args: Array<relationalStore.ValueType> = [
                bankId, q.qid, chapterId, qi, String(q.type), q.stem, optsJson, ansJson,
                q.explanation, q.points
              ];
              store.executeSync('INSERT INTO questions(bank_id,qid,chapter_id,ord,type,stem,options_json,' +
                'answer_json,explanation,points) VALUES(?,?,?,?,?,?,?,?,?,?) ' +
                'ON CONFLICT(bank_id,qid) DO UPDATE SET chapter_id=excluded.chapter_id, ord=excluded.ord, ' +
                'type=excluded.type, stem=excluded.stem, options_json=excluded.options_json, ' +
                'answer_json=excluded.answer_json, explanation=excluded.explanation, points=excluded.points',
                args);
            }
          }

          oldSigs.forEach((_sig: string, qid: string) => {
            if (!seen.has(qid)) {
              removed++;
              store.executeSync('DELETE FROM questions WHERE bank_id=? AND qid=?', [bankId, qid]);
              store.executeSync('DELETE FROM qstate WHERE bank_id=? AND qid=?', [bankId, qid]);
              store.executeSync('DELETE FROM attempts WHERE bank_id=? AND qid=?', [bankId, qid]);
            }
          });

          for (const cid of oldChapters) {
            const title = oldTitles.get(cid);
            if (title === undefined || !newTitles.has(title)) {
              store.executeSync('DELETE FROM chapters WHERE bank_id=? AND id=?', [bankId, cid]);
            }
          }
          store.executeSync('UPDATE banks SET asset_dir=?, updated_at=? WHERE id=?', [assetDir, now, bankId]);
        }
      }
      store.commit();
    } catch (e) {
      try {
        store.rollBack();
      } catch (rollbackErr) {
        // 忽略回滚异常
      }
      removeDirRecursive(tempAssets);
      const err = e as Error;
      throw new Error('保存题库失败：' + err.message);
    }

    // 替换资源目录
    try {
      removeDirRecursive(finalAssets);
      fs.renameSync(tempAssets, finalAssets);
    } catch (e) {
      removeDirRecursive(tempAssets);
      const err = e as Error;
      throw new Error('题库已保存，但资源目录替换失败：' + err.message);
    }

    return new SaveResult(bankId, parsed.name, created, inserted, updated, removed, totalNew);
  }
}
