/** 内閣府が公開している「国民の祝日」の CSV（Shift_JIS）。振替休日・国民の休日も含む。 */
export const CABINET_OFFICE_CSV_URL = 'https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv';

export interface NationalHoliday {
  /** yyyy/MM/dd。 */
  date: string;
  name: string;
}

/** 年月日が実在するならゼロ埋めした yyyy/MM/dd を返す。実在しなければ null。 */
export function normalizeYmd(year: number, month: number, day: number): string | null {
  if (!Number.isInteger(year) || !Number.isInteger(month) || !Number.isInteger(day)) {
    return null;
  }
  const d = new Date(Date.UTC(year, month - 1, day));
  if (d.getUTCFullYear() !== year || d.getUTCMonth() !== month - 1 || d.getUTCDate() !== day) {
    return null;
  }
  const pad = (n: number, w: number) => String(n).padStart(w, '0');
  return `${pad(year, 4)}/${pad(month, 2)}/${pad(day, 2)}`;
}

const LINE_PATTERN = /^(\d{4})\/(\d{1,2})\/(\d{1,2}),(.+)$/;

/**
 * 内閣府の CSV（文字コード変換済みのテキスト）を読む。見出し行や、日付として読めない行は無視する。
 * 名前では選別しない（CSV に載っているものがそのまま祝日）。
 */
export function parseCabinetOfficeCsv(text: string): NationalHoliday[] {
  const result: NationalHoliday[] = [];
  for (const line of text.split(/\r?\n/)) {
    const match = LINE_PATTERN.exec(line.trim());
    if (!match) {
      continue;
    }
    const date = normalizeYmd(Number(match[1]), Number(match[2]), Number(match[3]));
    const name = (match[4] ?? '').trim();
    if (date && name) {
      result.push({ date, name });
    }
  }
  return result;
}

/**
 * 内閣府の CSV を取得して読む。通信や HTTP のエラー、1件も読めなかった場合
 * （メンテナンスのページが返ったときなど）は例外にする。「祝日が無い」と取り違えないため。
 */
export async function fetchNationalHolidays(
  fetchImpl: typeof fetch = fetch
): Promise<NationalHoliday[]> {
  const response = await fetchImpl(CABINET_OFFICE_CSV_URL);
  if (!response.ok) {
    throw new Error(`内閣府の祝日データを取得できませんでした (HTTP ${response.status})`);
  }
  const text = new TextDecoder('shift_jis').decode(await response.arrayBuffer());
  const holidays = parseCabinetOfficeCsv(text);
  if (holidays.length === 0) {
    throw new Error('内閣府の祝日データを読めませんでした');
  }
  return holidays;
}
