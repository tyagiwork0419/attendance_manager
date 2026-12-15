import { formatDateJST, parseJstDateTime } from '../dateFormat.js';
import type { CalendarClient, CalendarEvent } from '../google/calendar.js';
import type { SheetsClient } from '../google/sheets.js';
import {
  appendHolidays,
  expandDateRange,
  holidaysSheetExists,
  loadHolidays,
  type Holiday,
} from '../holidays.js';
import { HOLIDAYS_SHEET_NAME } from '../config.js';
import type { NationalHoliday } from '../japaneseHolidays.js';
import { HOLIDAY_HEADER } from '../holidays.js';

/** 先取りしておく年数。予定の入力が翌年ぶんまで進んでいても拾えるようにする。 */
const CALENDAR_YEARS_FORWARD = 1;

export function currentJstYear(): number {
  const [year] = formatDateJST(new Date()).split('/');
  return Number(year);
}

export interface YearRange {
  start: number;
  end: number;
}

/**
 * 取得する年の範囲を決める。データのある年をすべて含め、現在の年と、
 * その先取りぶんも足す。
 */
export function yearRange(years: number[], currentYear: number = currentJstYear()): YearRange {
  const candidates = [...years, currentYear];
  const start = Math.min(...candidates);
  const end = Math.max(...candidates, currentYear + CALENDAR_YEARS_FORWARD);
  return { start, end };
}

export interface HolidayDeps {
  /** holidays シートがあるスプレッドシート。 */
  client: SheetsClient;
  /** 初回の移行でだけ使う（会社の休日カレンダーを一度だけ取り込む）。 */
  calendar: CalendarClient;
  companyHolidayCalendarId: string;
  /** 内閣府の祝日を取得する。 */
  fetchNational: () => Promise<NationalHoliday[]>;
}

function yearOf(date: string): number {
  return Number(date.slice(0, 4));
}

/** 会社の休日カレンダーの予定を、日ごとの休日に展開する（複数日の予定は各日に）。 */
function expandCompanyEvents(events: CalendarEvent[]): Holiday[] {
  const holidays: Holiday[] = [];
  for (const event of events) {
    const start = event.date.slice(0, 10);
    let dates: string[];
    try {
      dates = expandDateRange(start, event.endDate);
    } catch {
      dates = [start];
    }
    for (const date of dates) {
      holidays.push({ date, name: event.name, kind: 'company' });
    }
  }
  return holidays;
}

/**
 * 休日（日本の祝日と会社の休日）を返す。`holidays` シートが唯一の取得元。
 *
 * - シートが無ければ作り、内閣府の祝日と、会社の休日カレンダーの予定を一度だけ取り込む（移行）。
 * - 勤怠データのある年と今年のうち、日本の祝日が1件も無い年があれば、内閣府の CSV から足す
 *   （年が変わって最初の読み込みで、その年の祝日が自動で入る）。
 *
 * 内閣府に接続できなくても、シートの内容は返す（次の読み込みでもう一度試す）。
 */
export async function getEventsAction(
  deps: HolidayDeps,
  years: number[],
  currentYear: number = currentJstYear()
): Promise<CalendarEvent[]> {
  // 1回の呼び出しの中では、内閣府への接続は多くても1回（失敗も含めて使い回す）。
  let nationalPromise: Promise<NationalHoliday[]> | null = null;
  const fetchNationalOnce = async (): Promise<NationalHoliday[]> => {
    nationalPromise ??= deps.fetchNational();
    return nationalPromise;
  };

  if (!(await holidaysSheetExists(deps.client))) {
    await migrate(deps, yearRange(years, currentYear), fetchNationalOnce);
  }

  await fillMissingNational(deps, years, currentYear, fetchNationalOnce);

  const holidays = await loadHolidays(deps.client);
  return holidays.map((h) => ({ date: `${h.date} 00:00:00`, name: h.name }));
}

async function migrate(
  deps: HolidayDeps,
  range: YearRange,
  fetchNationalOnce: () => Promise<NationalHoliday[]>
): Promise<void> {
  await deps.client.ensureSheetWithHeader(HOLIDAYS_SHEET_NAME, HOLIDAY_HEADER);

  const items: Holiday[] = [];

  try {
    for (const h of await fetchNationalOnce()) {
      const y = yearOf(h.date);
      if (y >= range.start && y <= range.end) {
        items.push({ date: h.date, name: h.name, kind: 'national' });
      }
    }
  } catch (err) {
    console.warn('内閣府の祝日を取り込めませんでした。次の読み込みで再試行します', err);
  }

  if (deps.companyHolidayCalendarId) {
    try {
      const startDate = parseJstDateTime(`${range.start}/01/01 00:00:00`);
      const endDate = parseJstDateTime(`${range.end + 1}/01/01 00:00:00`);
      const events = await deps.calendar.listEvents(
        deps.companyHolidayCalendarId,
        startDate,
        endDate
      );
      items.push(...expandCompanyEvents(events));
    } catch (err) {
      console.warn('会社の休日カレンダーを取り込めませんでした。設定画面から手入力してください', err);
    }
  }

  await appendHolidays(deps.client, items);
}

async function fillMissingNational(
  deps: HolidayDeps,
  years: number[],
  currentYear: number,
  fetchNationalOnce: () => Promise<NationalHoliday[]>
): Promise<void> {
  const required = new Set<number>([...years, currentYear]);
  const withNational = new Set(
    (await loadHolidays(deps.client)).filter((h) => h.kind === 'national').map((h) => yearOf(h.date))
  );
  const missing = new Set([...required].filter((y) => !withNational.has(y)));
  if (missing.size === 0) {
    return;
  }

  try {
    const toAdd: Holiday[] = (await fetchNationalOnce())
      .filter((h) => missing.has(yearOf(h.date)))
      .map((h) => ({ date: h.date, name: h.name, kind: 'national' as const }));
    await appendHolidays(deps.client, toAdd);
  } catch (err) {
    console.warn('内閣府の祝日を取り込めませんでした。次の読み込みで再試行します', err);
  }
}
