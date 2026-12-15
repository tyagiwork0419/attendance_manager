import { describe, expect, it, vi } from 'vitest';
import type { CalendarClient } from '../src/google/calendar.js';
import { getEventsAction, yearRange, type HolidayDeps } from '../src/actions/getEvents.js';
import type { NationalHoliday } from '../src/japaneseHolidays.js';
import { HOLIDAY_HEADER, makeHolidaySheet } from './helpers/holidaySheet.js';

describe('yearRange', () => {
  it('spans from the earliest data year through one year past the current year', () => {
    expect(yearRange([2024, 2025], 2026)).toEqual({ start: 2024, end: 2027 });
  });

  it('falls back to the current year alone when no data years are given', () => {
    expect(yearRange([], 2026)).toEqual({ start: 2026, end: 2027 });
  });

  it('extends forward even if all data years are in the past', () => {
    expect(yearRange([2020], 2026)).toEqual({ start: 2020, end: 2027 });
  });
});

const CSV: NationalHoliday[] = [
  { date: '2025/01/01', name: '元日' },
  { date: '2026/01/01', name: '元日' },
  { date: '2026/05/06', name: '休日' },
  { date: '2027/01/01', name: '元日' },
  { date: '2028/01/01', name: '元日' },
];

function deps(
  sheet = makeHolidaySheet(),
  overrides: Partial<HolidayDeps> = {}
): HolidayDeps & { calendar: CalendarClient; fetchNational: ReturnType<typeof vi.fn> } {
  const calendar: CalendarClient = { listEvents: vi.fn(async () => []) };
  const fetchNational = vi.fn(async () => CSV);
  return {
    client: sheet,
    calendar,
    companyHolidayCalendarId: 'company@example.com',
    fetchNational,
    ...overrides,
  } as HolidayDeps & { calendar: CalendarClient; fetchNational: ReturnType<typeof vi.fn> };
}

describe('getEventsAction: first-time migration (no holidays sheet yet)', () => {
  it('creates the sheet, imports the national holidays in range and the company calendar, expanding multi-day events', async () => {
    const sheet = makeHolidaySheet();
    const d = deps(sheet);
    (d.calendar.listEvents as ReturnType<typeof vi.fn>).mockResolvedValue([
      { date: '2026/05/03 00:00:00', name: 'ゴールデンウィーク', endDate: '2026/05/05' },
      { date: '2026/08/13 00:00:00', name: 'お盆' },
    ]);

    const events = await getEventsAction(d, [2026], 2026);

    const dates = events.map((e) => e.date);
    expect(dates).toContain('2026/01/01 00:00:00'); // 元日
    expect(dates).toContain('2027/01/01 00:00:00'); // 範囲（翌年まで）
    expect(dates).not.toContain('2025/01/01 00:00:00'); // 範囲外
    expect(dates).not.toContain('2028/01/01 00:00:00');
    expect(dates).toEqual(
      expect.arrayContaining([
        '2026/05/03 00:00:00',
        '2026/05/04 00:00:00',
        '2026/05/05 00:00:00',
        '2026/08/13 00:00:00',
      ])
    );
    // 日本の祝日カレンダー（クリスマスが入っている方）は読まない。
    expect(d.calendar.listEvents).toHaveBeenCalledTimes(1);
    expect(d.calendar.listEvents).toHaveBeenCalledWith(
      'company@example.com',
      expect.any(Date),
      expect.any(Date)
    );
    expect(sheet.holidayRows()![0]).toEqual(HOLIDAY_HEADER);
  });

  it('does not treat Christmas as a holiday', async () => {
    const events = await getEventsAction(deps(), [2026], 2026);
    expect(events.map((e) => e.date)).not.toContain('2026/12/25 00:00:00');
  });

  it('still creates the sheet with national holidays when the company calendar cannot be read', async () => {
    const sheet = makeHolidaySheet();
    const d = deps(sheet);
    (d.calendar.listEvents as ReturnType<typeof vi.fn>).mockRejectedValue(new Error('not shared'));

    const events = await getEventsAction(d, [2026], 2026);

    expect(events.map((e) => e.date)).toContain('2026/01/01 00:00:00');
    expect(sheet.holidayRows()).not.toBeNull();
  });

  it('skips the company calendar when its id is blank', async () => {
    const d = deps(makeHolidaySheet(), { companyHolidayCalendarId: '' });
    await getEventsAction(d, [2026], 2026);
    expect(d.calendar.listEvents).not.toHaveBeenCalled();
  });
});

describe('getEventsAction: existing holidays sheet', () => {
  const full = [
    HOLIDAY_HEADER,
    ['2026/01/01', '元日', 'national'],
    ['2026/08/13', 'お盆', 'company'],
  ];

  it('returns the sheet as events without calling the calendar or the Cabinet Office', async () => {
    const d = deps(makeHolidaySheet(full));
    const events = await getEventsAction(d, [2026], 2026);

    expect(events).toEqual([
      { date: '2026/01/01 00:00:00', name: '元日' },
      { date: '2026/08/13 00:00:00', name: 'お盆' },
    ]);
    expect(d.calendar.listEvents).not.toHaveBeenCalled();
    expect(d.fetchNational).not.toHaveBeenCalled();
  });

  it('fills in the national holidays of the current year when the year has none (start of a new year)', async () => {
    const sheet = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    const d = deps(sheet);

    const events = await getEventsAction(d, [2026], 2027);

    expect(d.fetchNational).toHaveBeenCalledTimes(1);
    expect(events.map((e) => e.date)).toContain('2027/01/01 00:00:00');
    expect(d.calendar.listEvents).not.toHaveBeenCalled();
  });

  it('fills in a data year that has no national holidays', async () => {
    const sheet = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    const d = deps(sheet);

    const events = await getEventsAction(d, [2025, 2026], 2026);

    expect(events.map((e) => e.date)).toContain('2025/01/01 00:00:00');
  });

  it('does not add duplicates for years that already have holidays', async () => {
    const sheet = makeHolidaySheet([HOLIDAY_HEADER, ['2026/01/01', '元日', 'national']]);
    await getEventsAction(deps(sheet), [2025, 2026], 2026);
    const dates = sheet.holidayRows()!.map((r) => r[0]);
    expect(dates.filter((x) => x === '2026/01/01')).toHaveLength(1);
  });

  it('keeps serving the sheet when the Cabinet Office is unreachable', async () => {
    const sheet = makeHolidaySheet([HOLIDAY_HEADER, ['2025/01/01', '元日', 'national']]);
    const d = deps(sheet);
    d.fetchNational.mockRejectedValue(new Error('down'));

    const events = await getEventsAction(d, [2025], 2026);

    expect(events).toEqual([{ date: '2025/01/01 00:00:00', name: '元日' }]);
  });
});
