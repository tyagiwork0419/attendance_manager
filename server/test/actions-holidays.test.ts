import { describe, expect, it, vi } from 'vitest';
import {
  addCompanyHolidays,
  deleteHolidayAction,
  getHolidayList,
  importNationalHolidays,
} from '../src/actions/holidays.js';
import { HOLIDAY_HEADER, makeHolidaySheet } from './helpers/holidaySheet.js';

const USERS = [
  ['name', 'password', 'role'],
  ['八木', '111111', 'admin'],
  ['大滝', '222222', ''],
];

function sheet(rows?: string[][]) {
  return makeHolidaySheet(rows, { users: USERS });
}

const ROWS = [
  HOLIDAY_HEADER,
  ['2026/05/03', '憲法記念日', 'national'],
  ['2026/01/01', '元日', 'national'],
  ['2027/01/01', '元日', 'national'],
  ['2026/08/13', 'お盆', 'company'],
];

describe('getHolidayList', () => {
  it('returns the year’s holidays sorted by date, for an admin', async () => {
    const result = await getHolidayList(sheet(ROWS), { year: 2026 }, '八木');
    expect(result).toEqual({
      ok: true,
      result: [
        { date: '2026/01/01', name: '元日', kind: 'national' },
        { date: '2026/05/03', name: '憲法記念日', kind: 'national' },
        { date: '2026/08/13', name: 'お盆', kind: 'company' },
      ],
    });
  });

  it('rejects a non-admin', async () => {
    expect(await getHolidayList(sheet(ROWS), { year: 2026 }, '大滝')).toMatchObject({
      ok: false,
      code: 'admin_required',
    });
  });

  it('rejects an invalid year', async () => {
    expect(await getHolidayList(sheet(ROWS), { year: 'x' }, '八木')).toMatchObject({
      ok: false,
      code: 'invalid_request',
    });
  });
});

describe('addCompanyHolidays', () => {
  it('adds each day of a range as a company holiday', async () => {
    const client = sheet(ROWS);
    const result = await addCompanyHolidays(
      client,
      { startDate: '2026/04/29', endDate: '2026/05/02', holidayName: 'ゴールデンウィーク' },
      '八木'
    );
    expect(result).toEqual({ ok: true, result: { added: 4 } });
    const added = client.holidayRows()!.slice(ROWS.length);
    expect(added).toEqual([
      ['2026/04/29', 'ゴールデンウィーク', 'company'],
      ['2026/04/30', 'ゴールデンウィーク', 'company'],
      ['2026/05/01', 'ゴールデンウィーク', 'company'],
      ['2026/05/02', 'ゴールデンウィーク', 'company'],
    ]);
  });

  it('adds a single day when there is no end date, and trims the name', async () => {
    const client = sheet(ROWS);
    const result = await addCompanyHolidays(
      client,
      { startDate: '2026/12/31', holidayName: '  大晦日 ' },
      '八木'
    );
    expect(result).toEqual({ ok: true, result: { added: 1 } });
    expect(client.holidayRows()!.at(-1)).toEqual(['2026/12/31', '大晦日', 'company']);
  });

  it('does not duplicate a company holiday that already exists on that day', async () => {
    const client = sheet(ROWS);
    const result = await addCompanyHolidays(client, { startDate: '2026/08/13', holidayName: 'お盆' }, '八木');
    expect(result).toEqual({ ok: true, result: { added: 0 } });
  });

  it('rejects an empty name, a bad range, and a range that is too long', async () => {
    const client = sheet(ROWS);
    for (const args of [
      { startDate: '2026/05/01', holidayName: '' },
      { startDate: '2026/05/05', endDate: '2026/05/01', holidayName: 'x' },
      { startDate: '2026/01/01', endDate: '2026/12/31', holidayName: 'x' },
      { startDate: 'bad', holidayName: 'x' },
    ]) {
      expect(await addCompanyHolidays(client, args, '八木')).toMatchObject({
        ok: false,
        code: 'invalid_request',
      });
    }
    expect(client.appendValues).not.toHaveBeenCalled();
  });

  it('rejects a non-admin and writes nothing', async () => {
    const client = sheet(ROWS);
    const result = await addCompanyHolidays(client, { startDate: '2026/12/31', holidayName: 'x' }, '大滝');
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(client.appendValues).not.toHaveBeenCalled();
  });
});

describe('deleteHolidayAction', () => {
  it('removes the holiday of the given kind', async () => {
    const client = sheet(ROWS);
    const result = await deleteHolidayAction(client, { date: '2026/08/13', kind: 'company' }, '八木');
    expect(result).toEqual({ ok: true, result: { removed: true } });
  });

  it('reports nothing removed when it does not exist', async () => {
    const result = await deleteHolidayAction(sheet(ROWS), { date: '2026/09/09', kind: 'company' }, '八木');
    expect(result).toEqual({ ok: true, result: { removed: false } });
  });

  it('rejects a bad kind or date, and a non-admin', async () => {
    const client = sheet(ROWS);
    expect(await deleteHolidayAction(client, { date: '2026/08/13', kind: 'x' }, '八木')).toMatchObject({
      ok: false,
      code: 'invalid_request',
    });
    expect(await deleteHolidayAction(client, { date: 'bad', kind: 'company' }, '八木')).toMatchObject({
      ok: false,
      code: 'invalid_request',
    });
    expect(
      await deleteHolidayAction(client, { date: '2026/08/13', kind: 'company' }, '大滝')
    ).toMatchObject({ ok: false, code: 'admin_required' });
  });
});

describe('importNationalHolidays', () => {
  const csv = [
    { date: '2026/01/01', name: '元日' },
    { date: '2026/05/06', name: '休日' },
    { date: '2027/01/01', name: '元日' },
  ];

  it('adds only the missing national holidays of that year', async () => {
    const client = sheet(ROWS);
    const result = await importNationalHolidays(client, async () => csv, { year: 2026 }, '八木');
    expect(result).toEqual({ ok: true, result: { added: 1 } });
    expect(client.holidayRows()!.at(-1)).toEqual(['2026/05/06', '休日', 'national']);
  });

  it('reports an upstream failure without writing', async () => {
    const client = sheet(ROWS);
    const result = await importNationalHolidays(
      client,
      vi.fn(async () => {
        throw new Error('down');
      }),
      { year: 2026 },
      '八木'
    );
    expect(result).toMatchObject({ ok: false, code: 'upstream_error' });
    expect(client.appendValues).not.toHaveBeenCalled();
  });

  it('rejects a non-admin', async () => {
    const result = await importNationalHolidays(sheet(ROWS), async () => csv, { year: 2026 }, '大滝');
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('reports when the Cabinet Office has no data for the year yet', async () => {
    const result = await importNationalHolidays(sheet(ROWS), async () => csv, { year: 2030 }, '八木');
    expect(result).toMatchObject({ ok: false, code: 'upstream_error' });
  });
});
