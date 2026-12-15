import { describe, expect, it } from 'vitest';
import { MonthSheetCache } from '../src/monthSheetCache.js';

describe('MonthSheetCache', () => {
  it('remembers a year file id until the ttl passes', () => {
    let now = 1_000;
    const cache = new MonthSheetCache(10_000, () => now);

    expect(cache.getYearId('2026年')).toBeUndefined();
    cache.setYearId('2026年', 'id-1');
    expect(cache.getYearId('2026年')).toBe('id-1');

    now += 9_999;
    expect(cache.getYearId('2026年')).toBe('id-1');
    now += 2;
    expect(cache.getYearId('2026年')).toBeUndefined();
  });

  it('keeps different years separate', () => {
    const cache = new MonthSheetCache();
    cache.setYearId('2026年', 'a');
    cache.setYearId('2027年', 'b');
    expect(cache.getYearId('2026年')).toBe('a');
    expect(cache.getYearId('2027年')).toBe('b');
  });

  it('remembers that a month sheet exists, per year and month, until the ttl passes', () => {
    let now = 0;
    const cache = new MonthSheetCache(5_000, () => now);

    expect(cache.hasMonth('2026年', '8月')).toBe(false);
    cache.setMonth('2026年', '8月');
    expect(cache.hasMonth('2026年', '8月')).toBe(true);
    expect(cache.hasMonth('2026年', '9月')).toBe(false);
    expect(cache.hasMonth('2027年', '8月')).toBe(false);

    now += 5_001;
    expect(cache.hasMonth('2026年', '8月')).toBe(false);
  });

  it('forgets a year file id when told to, and its months with it', () => {
    const cache = new MonthSheetCache();
    cache.setYearId('2026年', 'a');
    cache.setMonth('2026年', '8月');
    cache.forgetYear('2026年');
    expect(cache.getYearId('2026年')).toBeUndefined();
    expect(cache.hasMonth('2026年', '8月')).toBe(false);
  });
});
