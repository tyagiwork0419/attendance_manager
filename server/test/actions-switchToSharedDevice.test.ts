import { describe, expect, it, vi } from 'vitest';
import type { SheetsClient } from '../src/google/sheets.js';
import { switchToSharedDevice } from '../src/actions/switchToSharedDevice.js';
import { sha256Hex } from '../src/crypto.js';

const DEVICE_HEADER = ['token_hash', 'user', 'label', 'created', 'last_used', 'revoked'];
const TOKEN = 'device-token';
const HASH = sha256Hex(TOKEN);

function makeClient(userRows: string[][], owner: string): SheetsClient {
  const deviceRows = [DEVICE_HEADER, [HASH, owner, '', '', '', 'FALSE']];
  return {
    getValues: vi.fn(async (range: string) => (range === 'devices' ? deviceRows : userRows)),
    batchUpdateValues: vi.fn(async () => {}),
    appendValues: vi.fn(async () => {}),
    ensureSheetWithHeader: vi.fn(async () => {}),
    listSheetNames: vi.fn(async () => []),
    ensureSheetCopiedFrom: vi.fn(async () => {}),
  };
}

const USERS = [
  ['name', 'password', 'role', 'shared_device'],
  ['八木', '111111', 'admin', ''],
  ['大滝', '222222', '', 'TRUE'],
  ['田中', '333333', '', ''],
];

describe('switchToSharedDevice', () => {
  it('turns an admin owner’s device into a shared device without a password', async () => {
    const client = makeClient(USERS, '八木');
    const result = await switchToSharedDevice(client, { user: '八木' }, HASH);

    expect(result).toEqual({ ok: true, result: { user: '', shared: true } });
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'devices!B2', values: [['']] },
    ]);
  });

  it('allows an owner who was granted the shared_device permission', async () => {
    const client = makeClient(USERS, '大滝');
    const result = await switchToSharedDevice(client, { user: '大滝' }, HASH);
    expect(result).toEqual({ ok: true, result: { user: '', shared: true } });
  });

  it('rejects an ordinary owner', async () => {
    const client = makeClient(USERS, '田中');
    const result = await switchToSharedDevice(client, { user: '田中' }, HASH);
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });

  it('rejects a device that is already shared (no owner)', async () => {
    const client = makeClient(USERS, '');
    const result = await switchToSharedDevice(client, { user: '' }, HASH);
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });

  it('rejects an owner who is no longer in the users sheet', async () => {
    const client = makeClient(USERS, '消えた人');
    const result = await switchToSharedDevice(client, { user: '消えた人' }, HASH);
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });
});
