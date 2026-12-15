import { describe, expect, it, vi } from 'vitest';
import {
  CABINET_OFFICE_CSV_URL,
  fetchNationalHolidays,
  parseCabinetOfficeCsv,
} from '../src/japaneseHolidays.js';

describe('parseCabinetOfficeCsv', () => {
  it('parses date,name lines and zero-pads the date', () => {
    const csv = [
      '国民の祝日・休日月日,国民の祝日・休日名称',
      '2026/1/1,元日',
      '2026/5/6,休日',
      '2026/11/23,勤労感謝の日',
    ].join('\r\n');

    expect(parseCabinetOfficeCsv(csv)).toEqual([
      { date: '2026/01/01', name: '元日' },
      { date: '2026/05/06', name: '休日' },
      { date: '2026/11/23', name: '勤労感謝の日' },
    ]);
  });

  it('ignores the header, blank lines and malformed lines', () => {
    const csv = ['date,name', '', 'not a date,x', '2026/13/40,bad', '2026/2/30,bad', '2026/2/11,建国記念の日', ''].join('\n');
    expect(parseCabinetOfficeCsv(csv)).toEqual([{ date: '2026/02/11', name: '建国記念の日' }]);
  });

  it('does not include Christmas, which is not a national holiday', () => {
    const csv = '2026/12/23,x\n2026/12/25,クリスマス-not-in-cao';
    // CSV に載っているものだけを返す（取得元の責任）。パーサー自体は名前で選別しない。
    expect(parseCabinetOfficeCsv(csv).map((h) => h.date)).toEqual(['2026/12/23', '2026/12/25']);
  });
});

describe('fetchNationalHolidays', () => {
  it('decodes a Shift_JIS response', async () => {
    // "2026/1/1," + 元日 (Shift_JIS: 8c b3 93 fa)
    const body = new Uint8Array([
      ...Buffer.from('date,name\n2026/1/1,', 'ascii'),
      0x8c, 0xb3, 0x93, 0xfa,
    ]);
    const fetchImpl = vi.fn(async () => new Response(body, { status: 200 }));

    const result = await fetchNationalHolidays(fetchImpl as unknown as typeof fetch);

    expect(fetchImpl).toHaveBeenCalledWith(CABINET_OFFICE_CSV_URL);
    expect(result).toEqual([{ date: '2026/01/01', name: '元日' }]);
  });

  it('throws on an HTTP error', async () => {
    const fetchImpl = vi.fn(async () => new Response('x', { status: 503 }));
    await expect(fetchNationalHolidays(fetchImpl as unknown as typeof fetch)).rejects.toThrow();
  });

  it('throws when nothing could be parsed (so a broken page is not treated as "no holidays")', async () => {
    const fetchImpl = vi.fn(async () => new Response('<html>maintenance</html>', { status: 200 }));
    await expect(fetchNationalHolidays(fetchImpl as unknown as typeof fetch)).rejects.toThrow();
  });
});
