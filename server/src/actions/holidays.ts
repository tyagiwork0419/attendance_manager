import type { SheetsClient } from '../google/sheets.js';
import {
  appendHolidays,
  deleteHoliday,
  expandDateRange,
  isValidYmd,
  loadHolidays,
  type Holiday,
  type HolidayKind,
} from '../holidays.js';
import type { NationalHoliday } from '../japaneseHolidays.js';
import { fail, ok, type ActionResult } from '../result.js';
import { verifyAdmin } from './adminSettings.js';

type AdminArgs = { name?: unknown; password?: unknown };

const MAX_NAME_LENGTH = 50;

function parseYear(value: unknown): number | null {
  const year = Number(value);
  return Number.isInteger(year) && year >= 1955 && year <= 2100 ? year : null;
}

const invalid = (message: string) => fail(message, 'invalid_request');

/** その年の休日の一覧（日付順）。管理者のみ。 */
export async function getHolidayList(
  client: SheetsClient,
  args: AdminArgs & { year?: unknown },
  actor?: string
): Promise<ActionResult<Holiday[]>> {
  const verified = await verifyAdmin(client, args, '管理者のみ利用できます', actor);
  if ('error' in verified) {
    return verified.error;
  }
  const year = parseYear(args.year);
  if (year === null) {
    return invalid('年を指定してください');
  }
  const prefix = `${year}/`;
  const list = (await loadHolidays(client))
    .filter((h) => h.date.startsWith(prefix))
    .sort((a, b) => a.date.localeCompare(b.date) || a.kind.localeCompare(b.kind));
  return ok(list);
}

/**
 * 会社の休日を、開始日〜終了日（省略可）の各日に追加する。管理者のみ。
 * 休日の名前は `holidayName`（`name` は管理者の確認用なので使わない）。
 */
export async function addCompanyHolidays(
  client: SheetsClient,
  args: AdminArgs & { startDate?: unknown; endDate?: unknown; holidayName?: unknown },
  actor?: string
): Promise<ActionResult<{ added: number }>> {
  const verified = await verifyAdmin(client, args, '管理者のみ追加できます', actor);
  if ('error' in verified) {
    return verified.error;
  }

  const name = String(args.holidayName ?? '').trim();
  if (!name) {
    return invalid('名前を入力してください');
  }
  if (name.length > MAX_NAME_LENGTH) {
    return invalid(`名前は${MAX_NAME_LENGTH}文字までです`);
  }

  let dates: string[];
  try {
    dates = expandDateRange(String(args.startDate ?? ''), args.endDate ? String(args.endDate) : undefined);
  } catch (err) {
    return invalid(err instanceof Error ? err.message : '日付が不正です');
  }

  const added = await appendHolidays(
    client,
    dates.map((date) => ({ date, name, kind: 'company' as const }))
  );
  return ok({ added });
}

/** 休日を1件削除する（日付と種別で指定）。管理者のみ。 */
export async function deleteHolidayAction(
  client: SheetsClient,
  args: AdminArgs & { date?: unknown; kind?: unknown },
  actor?: string
): Promise<ActionResult<{ removed: boolean }>> {
  const verified = await verifyAdmin(client, args, '管理者のみ削除できます', actor);
  if ('error' in verified) {
    return verified.error;
  }
  const date = String(args.date ?? '');
  const kind = String(args.kind ?? '');
  if (!isValidYmd(date)) {
    return invalid('日付が不正です');
  }
  if (kind !== 'national' && kind !== 'company') {
    return invalid('種別が不正です');
  }
  return ok({ removed: await deleteHoliday(client, date, kind as HolidayKind) });
}

/** その年の日本の祝日を内閣府の CSV から取り込み直す（無い日だけ足す）。管理者のみ。 */
export async function importNationalHolidays(
  client: SheetsClient,
  fetchNational: () => Promise<NationalHoliday[]>,
  args: AdminArgs & { year?: unknown },
  actor?: string
): Promise<ActionResult<{ added: number }>> {
  const verified = await verifyAdmin(client, args, '管理者のみ取り込めます', actor);
  if ('error' in verified) {
    return verified.error;
  }
  const year = parseYear(args.year);
  if (year === null) {
    return invalid('年を指定してください');
  }

  let all: NationalHoliday[];
  try {
    all = await fetchNational();
  } catch (err) {
    console.warn('内閣府の祝日を取得できませんでした', err);
    return fail('内閣府の祝日データを取得できませんでした。しばらくしてからもう一度お試しください', 'upstream_error');
  }

  const prefix = `${year}/`;
  const ofYear = all.filter((h) => h.date.startsWith(prefix));
  if (ofYear.length === 0) {
    return fail(`${year}年の祝日データはまだ公開されていません`, 'upstream_error');
  }

  const added = await appendHolidays(
    client,
    ofYear.map((h) => ({ date: h.date, name: h.name, kind: 'national' as const }))
  );
  return ok({ added });
}
