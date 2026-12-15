import { vi } from 'vitest';
import type { SheetsClient } from '../../src/google/sheets.js';

export const HOLIDAY_HEADER = ['date', 'name', 'kind'];

export interface FakeHolidaySheet extends SheetsClient {
  /** holidays シートの現在の中身（シートが無ければ null）。 */
  holidayRows(): string[][] | null;
}

/**
 * holidays シートだけを状態付きで持つフェイク。initial が undefined ならシートが無い状態から始める。
 * 他のシート（users など）は空で返す。
 */
export function makeHolidaySheet(
  initial?: string[][],
  /** holidays 以外のシート（users, devices など）の中身。キーはシート名。 */
  others: Record<string, string[][]> = {}
): FakeHolidaySheet {
  let rows: string[][] | null = initial ? initial.map((r) => [...r]) : null;

  const client: FakeHolidaySheet = {
    getValues: vi.fn(async (range: string) => {
      if (range.startsWith('holidays')) {
        if (!rows) {
          throw new Error('Unable to parse range: holidays');
        }
        return rows.map((r) => [...r]);
      }
      return (others[range] ?? []).map((r) => [...r]);
    }),
    appendValues: vi.fn(async (range: string, values: unknown[][]) => {
      if (!range.startsWith('holidays') || !rows) {
        throw new Error('append to a missing sheet');
      }
      for (const v of values) {
        rows.push(v.map((x) => String(x)));
      }
    }),
    batchUpdateValues: vi.fn(async (updates: { range: string; values: unknown[][] }[]) => {
      for (const u of updates) {
        const m = /^holidays!A(\d+):C(\d+)$/.exec(u.range);
        if (!m || !rows) {
          throw new Error(`unexpected range: ${u.range}`);
        }
        rows[Number(m[1]) - 1] = (u.values[0] ?? []).map((x) => String(x));
      }
    }),
    ensureSheetWithHeader: vi.fn(async (name: string, header: string[]) => {
      if (name === 'holidays' && !rows) {
        rows = [header];
      }
    }),
    listSheetNames: vi.fn(async () => (rows ? ['users', 'holidays'] : ['users'])),
    ensureSheetCopiedFrom: vi.fn(async () => {}),
    holidayRows: () => (rows ? rows.map((r) => [...r]) : null),
  };
  return client;
}
