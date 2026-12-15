import { describe, expect, it, vi } from 'vitest';
import type { SheetsClient } from '../src/google/sheets.js';
import { getDeviceInfo } from '../src/actions/getDeviceInfo.js';

function makeClient(userRows: string[][]): SheetsClient {
  return {
    getValues: vi.fn(async () => userRows),
    batchUpdateValues: vi.fn(async () => {}),
    appendValues: vi.fn(async () => {}),
    ensureSheetWithHeader: vi.fn(async () => {}),
    listSheetNames: vi.fn(async () => []),
    ensureSheetCopiedFrom: vi.fn(async () => {}),
  };
}

const USERS = [
  ['name', 'password', 'role'],
  ['八木', '111111', 'admin'],
  ['大滝', '222222', ''],
];

describe('getDeviceInfo', () => {
  it('reports an admin owner', async () => {
    expect(await getDeviceInfo(makeClient(USERS), { user: '八木' })).toEqual({
      user: '八木',
      isAdmin: true,
      canShare: true,
    });
  });

  it('reports an ordinary owner', async () => {
    expect(await getDeviceInfo(makeClient(USERS), { user: '大滝' })).toEqual({
      user: '大滝',
      isAdmin: false,
      canShare: false,
    });
  });

  it('reports a shared device (no owner) as not admin without reading the sheet', async () => {
    const client = makeClient(USERS);
    expect(await getDeviceInfo(client, { user: '' })).toEqual({
      user: '',
      isAdmin: false,
      canShare: false,
    });
    expect(client.getValues).not.toHaveBeenCalled();
  });

  it('reports an owner who has been removed from the users sheet as not admin', async () => {
    expect(await getDeviceInfo(makeClient(USERS), { user: '消えた人' })).toEqual({
      user: '消えた人',
      isAdmin: false,
      canShare: false,
    });
  });

  it('reports canShare for an owner granted the shared_device permission', async () => {
    const client = makeClient([
      ['name', 'password', 'role', 'shared_device'],
      ['大滝', '222222', '', 'TRUE'],
    ]);
    expect(await getDeviceInfo(client, { user: '大滝' })).toEqual({
      user: '大滝',
      isAdmin: false,
      canShare: true,
    });
  });

  it('never includes a password', async () => {
    const result = await getDeviceInfo(makeClient(USERS), { user: '八木' });
    expect(JSON.stringify(result)).not.toContain('111111');
  });
});
