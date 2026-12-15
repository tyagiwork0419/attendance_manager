import { HOLIDAYS_SHEET_NAME } from './config.js';
import type { SheetsClient } from './google/sheets.js';
import { normalizeYmd } from './japaneseHolidays.js';

export type HolidayKind = 'national' | 'company';

export interface Holiday {
  /** yyyy/MM/dd。 */
  date: string;
  name: string;
  kind: HolidayKind;
}

export const HOLIDAY_HEADER = ['date', 'name', 'kind'];

/** 範囲で追加できる最大日数（入力ミスで何百日も入るのを防ぐ）。 */
export const MAX_RANGE_DAYS = 62;

const YMD_PATTERN = /^(\d{4})\/(\d{2})\/(\d{2})$/;

/** yyyy/MM/dd で、実在する日付か。 */
export function isValidYmd(value: string): boolean {
  const match = YMD_PATTERN.exec(value);
  return !!match && normalizeYmd(Number(match[1]), Number(match[2]), Number(match[3])) === value;
}

function isKind(value: string): value is HolidayKind {
  return value === 'national' || value === 'company';
}

/** 開始日から終了日まで（両端を含む）の日付を yyyy/MM/dd で返す。終了日が無ければ開始日だけ。 */
export function expandDateRange(start: string, end?: string): string[] {
  if (!isValidYmd(start)) {
    throw new Error(`日付の形式が不正です: ${start}`);
  }
  const last = end === undefined || end === '' ? start : end;
  if (!isValidYmd(last)) {
    throw new Error(`日付の形式が不正です: ${last}`);
  }
  const toUtc = (s: string) => {
    const m = YMD_PATTERN.exec(s)!;
    return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  };
  const from = toUtc(start);
  const to = toUtc(last);
  if (to < from) {
    throw new Error('終了日は開始日以降にしてください');
  }
  const days = Math.round((to - from) / 86400000) + 1;
  if (days > MAX_RANGE_DAYS) {
    throw new Error(`一度に追加できるのは${MAX_RANGE_DAYS}日までです`);
  }
  const dates: string[] = [];
  for (let i = 0; i < days; i++) {
    const d = new Date(from + i * 86400000);
    dates.push(normalizeYmd(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate())!);
  }
  return dates;
}

export async function holidaysSheetExists(client: SheetsClient): Promise<boolean> {
  return (await client.listSheetNames()).includes(HOLIDAYS_SHEET_NAME);
}

function columnsOf(header: string[]): { date: number; name: number; kind: number } {
  const find = (key: string, fallback: number) => {
    const i = header.indexOf(key);
    return i >= 0 ? i : fallback;
  };
  return { date: find('date', 0), name: find('name', 1), kind: find('kind', 2) };
}

interface SheetRow extends Holiday {
  /** シート上の行番号（1始まり。見出し行が1）。 */
  rowNumber: number;
}

async function readRows(client: SheetsClient): Promise<SheetRow[]> {
  const rows = await client.getValues(HOLIDAYS_SHEET_NAME);
  const col = columnsOf(rows[0] ?? []);
  const result: SheetRow[] = [];
  for (let i = 1; i < rows.length; i++) {
    const row = rows[i] ?? [];
    const date = String(row[col.date] ?? '').trim();
    const kind = String(row[col.kind] ?? '').trim();
    if (!isValidYmd(date) || !isKind(kind)) {
      continue;
    }
    result.push({ date, name: String(row[col.name] ?? '').trim(), kind, rowNumber: i + 1 });
  }
  return result;
}

/** 休日の一覧をシートの並びで返す。同じ日付・種別の重複は1件にまとめる。 */
export async function loadHolidays(client: SheetsClient): Promise<Holiday[]> {
  const seen = new Set<string>();
  const holidays: Holiday[] = [];
  for (const row of await readRows(client)) {
    const key = `${row.date}|${row.kind}`;
    if (seen.has(key)) {
      continue;
    }
    seen.add(key);
    holidays.push({ date: row.date, name: row.name, kind: row.kind });
  }
  return holidays;
}

/**
 * 休日を追記する。シートが無ければ作る。同じ日付・種別がすでにあるものは足さない。
 * 実際に足した件数を返す。
 */
export async function appendHolidays(client: SheetsClient, items: Holiday[]): Promise<number> {
  await client.ensureSheetWithHeader(HOLIDAYS_SHEET_NAME, HOLIDAY_HEADER);

  const known = new Set((await readRows(client)).map((r) => `${r.date}|${r.kind}`));
  const toAdd: Holiday[] = [];
  for (const item of items) {
    const key = `${item.date}|${item.kind}`;
    if (known.has(key)) {
      continue;
    }
    known.add(key);
    toAdd.push(item);
  }

  if (toAdd.length > 0) {
    await client.appendValues(
      HOLIDAYS_SHEET_NAME,
      toAdd.map((h) => [h.date, h.name, h.kind])
    );
  }
  return toAdd.length;
}

/**
 * 日付・種別が一致する行を空にする（行そのものは消さない。SheetsClient に行削除が無いため）。
 * 空にした行があれば true。
 */
export async function deleteHoliday(
  client: SheetsClient,
  date: string,
  kind: HolidayKind
): Promise<boolean> {
  const targets = (await readRows(client)).filter((r) => r.date === date && r.kind === kind);
  if (targets.length === 0) {
    return false;
  }
  await client.batchUpdateValues(
    targets.map((r) => ({
      range: `${HOLIDAYS_SHEET_NAME}!A${r.rowNumber}:C${r.rowNumber}`,
      values: [['', '', '']],
    }))
  );
  return true;
}
