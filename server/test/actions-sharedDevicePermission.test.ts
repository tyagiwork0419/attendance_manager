import { describe, expect, it, vi } from 'vitest';
import type { SheetsClient } from '../src/google/sheets.js';
import {
  getSharedDevicePermissions,
  setSharedDevicePermission,
} from '../src/actions/sharedDevicePermission.js';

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
  ['name', 'password', 'role', 'shared_device'],
  ['八木', '111111', 'admin', ''],
  ['大滝', '222222', '', ''],
  ['田中', '333333', '', 'TRUE'],
];

describe('getSharedDevicePermissions', () => {
  it('returns every user with isAdmin / canShare, and no passwords, for an admin', async () => {
    const result = await getSharedDevicePermissions(makeClient(USERS), {
      name: '八木',
      password: '111111',
    });
    expect(result).toEqual({
      ok: true,
      result: [
        { name: '八木', isAdmin: true, canShare: false },
        { name: '大滝', isAdmin: false, canShare: false },
        { name: '田中', isAdmin: false, canShare: true },
      ],
    });
    expect(JSON.stringify(result)).not.toMatch(/111111|222222|333333/);
  });

  it('rejects a non-admin', async () => {
    const result = await getSharedDevicePermissions(makeClient(USERS), {
      name: '大滝',
      password: '222222',
    });
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('rejects a wrong admin password', async () => {
    const result = await getSharedDevicePermissions(makeClient(USERS), {
      name: '八木',
      password: 'wrong',
    });
    expect(result).toMatchObject({ ok: false, code: 'invalid_credentials' });
  });
});

describe('setSharedDevicePermission', () => {
  it('lets an admin grant the permission to an ordinary user', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '八木',
      password: '111111',
      target: '大滝',
      allowed: true,
    });
    expect(result).toEqual({ ok: true, result: { name: '大滝', canShare: true } });
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!D3', values: [['TRUE']] },
    ]);
  });

  it('lets an admin revoke it', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '八木',
      password: '111111',
      target: '田中',
      allowed: false,
    });
    expect(result).toEqual({ ok: true, result: { name: '田中', canShare: false } });
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!D4', values: [['FALSE']] },
    ]);
  });

  it('refuses a non-admin, even when granting to themselves', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '大滝',
      password: '222222',
      target: '大滝',
      allowed: true,
    });
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });

  it('refuses to change an admin (admins always have it)', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '八木',
      password: '111111',
      target: '八木',
      allowed: false,
    });
    expect(result).toMatchObject({ ok: false, code: 'invalid_target' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });

  it('refuses an unknown target', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '八木',
      password: '111111',
      target: '存在しない人',
      allowed: true,
    });
    expect(result).toMatchObject({ ok: false, code: 'user_not_found' });
  });

  it('requires allowed to be a boolean', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(client, {
      name: '八木',
      password: '111111',
      target: '大滝',
      allowed: 'yes',
    });
    expect(result).toMatchObject({ ok: false, code: 'invalid_request' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });
});

describe('shared-device permission actions without a password', () => {
  it('lists permissions for a server-verified admin actor', async () => {
    const result = await getSharedDevicePermissions(makeClient(USERS), {}, '八木');
    expect(result.ok).toBe(true);
  });

  it('grants the permission for a server-verified admin actor', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(
      client,
      { target: '大滝', allowed: true },
      '八木'
    );
    expect(result).toEqual({ ok: true, result: { name: '大滝', canShare: true } });
    expect(client.batchUpdateValues).toHaveBeenCalled();
  });

  it('rejects a non-admin actor', async () => {
    const client = makeClient(USERS);
    const result = await setSharedDevicePermission(
      client,
      { target: '大滝', allowed: true },
      '田中'
    );
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });
});
