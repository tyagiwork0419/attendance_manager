import { describe, expect, it } from 'vitest';
import {
  appendHolidays,
  deleteHoliday,
  expandDateRange,
  holidaysSheetExists,
  loadHolidays,
} from '../src/holidays.js';
import { HOLIDAY_HEADER, makeHolidaySheet } from './helpers/holidaySheet.js';

describe('expandDateRange', () => {
  it('returns a single day when there is no end date', () => {
    expect(expandDateRange('2026/05/03')).toEqual(['2026/05/03']);
  });

  it('expands inclusive of both ends, across month ends', () => {
    expect(expandDateRange('2026/04/29', '2026/05/02')).toEqual([
      '2026/04/29',
      '2026/04/30',
      '2026/05/01',
      '2026/05/02',
    ]);
  });

  it('handles the year end', () => {
    expect(expandDateRange('2026/12/30', '2027/01/02')).toEqual([
      '2026/12/30',
      '2026/12/31',
      '2027/01/01',
      '2027/01/02',
    ]);
  });

  it('rejects an end date before the start date', () => {
    expect(() => expandDateRange('2026/05/05', '2026/05/03')).toThrow();
  });

  it('rejects a range longer than the limit', () => {
    expect(() => expandDateRange('2026/01/01', '2026/12/31')).toThrow();
    expect(expandDateRange('2026/01/01', '2026/03/03')).toHaveLength(62);
  });

  it('rejects invalid dates', () => {
    expect(() => expandDateRange('2026/02/30')).toThrow();
    expect(() => expandDateRange('2026-05-03')).toThrow();
    expect(() => expandDateRange('')).toThrow();
  });
});

describe('loadHolidays', () => {
  it('reads rows by header name, skipping blank dates and unknown kinds', async () => {
    const client = makeHolidaySheet([
      HOLIDAY_HEADER,
      ['2026/01/01', '元日', 'national'],
      ['', '', ''],
      ['2026/05/03', 'GW', 'company'],
      ['2026/06/01', '?', 'other'],
    ]);
    expect(await loadHolidays(client)).toEqual([
      { date: '2026/01/01', name: '元日', kind: 'national' },
      { date: '2026/05/03', name: 'GW', kind: 'company' },
    ]);
  });

  it('collapses duplicate date+kind rows into one', async () => {
    const client = makeHolidaySheet([
      HOLIDAY_HEADER,
      ['2026/01/01', '元日', 'national'],
      ['2026/01/01', '元日', 'national'],
      ['2026/01/01', '会社', 'company'],
    ]);
    expect(await loadHolidays(client)).toHaveLength(2);
  });
});

describe('holidaysSheetExists / appendHolidays', () => {
  it('reports whether the sheet exists', async () => {
    expect(await holidaysSheetExists(makeHolidaySheet())).toBe(false);
    expect(await holidaysSheetExists(makeHolidaySheet([HOLIDAY_HEADER]))).toBe(true);
  });

  it('creates the sheet when missing and appends', async () => {
    const client = makeHolidaySheet();
    const added = await appendHolidays(client, [{ date: '2026/01/01', name: '元日', kind: 'national' }]);
    expect(added).toBe(1);
    expect(client.holidayRows()).toEqual([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
  });

  it('skips rows that already exist for the same date and kind', async () => {
    const client = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    const added = await appendHolidays(client, [
      { date: '2026/01/01', name: '元日', kind: 'national' },
      { date: '2026/01/01', name: '会社の休み', kind: 'company' },
      { date: '2026/01/02', name: '休み', kind: 'company' },
      { date: '2026/01/02', name: '休み', kind: 'company' },
    ]);
    expect(added).toBe(2);
    expect(client.holidayRows()).toHaveLength(4);
  });

  it('does not write anything when there is nothing new', async () => {
    const client = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    expect(await appendHolidays(client, [{ date: '2026/01/01', name: '元日', kind: 'national' }])).toBe(0);
    expect(client.appendValues).not.toHaveBeenCalled();
  });
});

describe('deleteHoliday', () => {
  it('blanks the matching row and leaves the others', async () => {
    const client = makeHolidaySheet([
      HOLIDAY_HEADER,
      ['2026/01/01', '元日', 'national'],
      ['2026/01/01', '会社', 'company'],
    ]);
    expect(await deleteHoliday(client, '2026/01/01', 'company')).toBe(true);
    expect(client.holidayRows()).toEqual([
      HOLIDAY_HEADER,
      ['2026/01/01', '元日', 'national'],
      ['', '', ''],
    ]);
    expect(await loadHolidays(client)).toEqual([
      { date: '2026/01/01', name: '元日', kind: 'national' },
    ]);
  });

  it('returns false when nothing matches', async () => {
    const client = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    expect(await deleteHoliday(client, '2026/02/01', 'national')).toBe(false);
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });

  it('blanks every duplicate row', async () => {
    const client = makeHolidaySheet([
      HOLIDAY_HEADER,
      ['2026/01/01', '元日', 'national'],
      ['2026/01/01', '元日', 'national'],
    ]);
    await deleteHoliday(client, '2026/01/01', 'national');
    expect(await loadHolidays(client)).toEqual([]);
  });
});
