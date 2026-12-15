import { describe, expect, it, vi } from 'vitest';
import type { SheetsClient } from '../src/google/sheets.js';
import {
  isAdmin,
  loadUserRecord,
  loadUsers,
  listUserNames,
  listUserPermissions,
  canUseSharedDevice,
  writeUserPassword,
  writeUserSharedPermission,
} from '../src/users.js';

function makeClient(rows: string[][]): SheetsClient {
  return {
    getValues: vi.fn(async () => rows),
    batchUpdateValues: vi.fn(async () => {}),
    appendValues: vi.fn(async () => {}),
    ensureSheetWithHeader: vi.fn(async () => {}),
    listSheetNames: vi.fn(async () => []),
    ensureSheetCopiedFrom: vi.fn(async () => {}),
  };
}

describe('loadUsers', () => {
  it('resolves columns by header name regardless of order', async () => {
    const client = makeClient([
      ['role', 'id', 'password', 'name'],
      ['admin', '1', '111111', '八木'],
      ['', '2', '222222', '大滝'],
    ]);
    const users = await loadUsers(client);
    expect(users).toEqual([
      { name: '八木', password: '111111', role: 'admin', canShare: false },
      { name: '大滝', password: '222222', role: '', canShare: false },
    ]);
  });

  it('skips rows with an empty name', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['', '1234'],
      ['八木', '111111'],
    ]);
    const users = await loadUsers(client);
    expect(users).toEqual([
      { name: '八木', password: '111111', role: '', canShare: false },
    ]);
  });

  it('treats a missing role column as empty role for every user', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
    ]);
    const users = await loadUsers(client);
    expect(users[0]?.role).toBe('');
  });

  it('returns an empty list when the sheet has only a header row', async () => {
    const client = makeClient([['name', 'password']]);
    expect(await loadUsers(client)).toEqual([]);
  });

  it('throws when the sheet is missing required columns', async () => {
    const client = makeClient([
      ['id', 'foo'],
      ['1', 'x'],
    ]);
    await expect(loadUsers(client)).rejects.toThrow(/name.*password|password.*name/i);
  });

  it('lowercases and trims the role value', async () => {
    const client = makeClient([
      ['name', 'password', 'role'],
      ['八木', '1', ' Admin '],
    ]);
    const users = await loadUsers(client);
    expect(users[0]?.role).toBe('admin');
  });
});

describe('isAdmin', () => {
  it('is true only when role is exactly "admin"', () => {
    expect(isAdmin({ name: 'a', password: 'p', role: 'admin', canShare: false })).toBe(true);
    expect(isAdmin({ name: 'a', password: 'p', role: 'user', canShare: false })).toBe(false);
    expect(isAdmin({ name: 'a', password: 'p', role: '', canShare: false })).toBe(false);
    expect(isAdmin(null)).toBe(false);
  });
});

describe('loadUserRecord', () => {
  it('finds a user by exact name match', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
    ]);
    expect(await loadUserRecord(client, '八木')).toEqual({
      name: '八木',
      password: '111111',
      role: '',
      canShare: false,
    });
  });

  it('returns null when no user matches', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
    ]);
    expect(await loadUserRecord(client, '大滝')).toBeNull();
  });
});

describe('listUserNames', () => {
  it('returns names only, no passwords', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
      ['大滝', '222222'],
    ]);
    expect(await listUserNames(client)).toEqual(['八木', '大滝']);
  });
});

describe('writeUserPassword', () => {
  it("updates the matching user's password cell", async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
      ['大滝', '222222'],
    ]);
    await writeUserPassword(client, '大滝', '0123456');
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!B3', values: [['0123456']] },
    ]);
  });

  it('resolves the password column by header name, not a fixed position', async () => {
    const client = makeClient([
      ['password', 'name'],
      ['111111', '八木'],
    ]);
    await writeUserPassword(client, '八木', 'newpass');
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!A2', values: [['newpass']] },
    ]);
  });

  it('throws when no user matches the given name', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
    ]);
    await expect(writeUserPassword(client, '大滝', 'x')).rejects.toThrow(/大滝/);
  });
});

describe('shared_device permission column', () => {
  it('reads canShare from the shared_device column (TRUE / 1 / はい)', async () => {
    const client = makeClient([
      ['name', 'password', 'role', 'shared_device'],
      ['八木', '1', 'admin', ''],
      ['大滝', '2', '', 'TRUE'],
      ['田中', '3', '', '1'],
      ['佐藤', '4', '', 'はい'],
      ['鈴木', '5', '', 'FALSE'],
    ]);
    const users = await loadUsers(client);
    expect(users.map((u) => u.canShare)).toEqual([false, true, true, true, false]);
  });

  it('treats a missing shared_device column as no permission for everyone', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['大滝', '2'],
    ]);
    expect((await loadUsers(client))[0]?.canShare).toBe(false);
  });
});

describe('canUseSharedDevice', () => {
  const base = { name: 'a', password: 'p' };
  it('is true for admins and for users granted the permission', () => {
    expect(canUseSharedDevice({ ...base, role: 'admin', canShare: false })).toBe(true);
    expect(canUseSharedDevice({ ...base, role: '', canShare: true })).toBe(true);
  });

  it('is false for ordinary users and for null', () => {
    expect(canUseSharedDevice({ ...base, role: '', canShare: false })).toBe(false);
    expect(canUseSharedDevice(null)).toBe(false);
  });
});

describe('listUserPermissions', () => {
  it('returns name, isAdmin and canShare without any password', async () => {
    const client = makeClient([
      ['name', 'password', 'role', 'shared_device'],
      ['八木', '111111', 'admin', ''],
      ['大滝', '222222', '', 'TRUE'],
    ]);
    const result = await listUserPermissions(client);
    expect(result).toEqual([
      { name: '八木', isAdmin: true, canShare: false },
      { name: '大滝', isAdmin: false, canShare: true },
    ]);
    expect(JSON.stringify(result)).not.toContain('111111');
  });
});

describe('writeUserSharedPermission', () => {
  it('writes TRUE / FALSE into the existing shared_device column', async () => {
    const client = makeClient([
      ['name', 'password', 'role', 'shared_device'],
      ['八木', '111111', 'admin', ''],
      ['大滝', '222222', '', ''],
    ]);
    await writeUserSharedPermission(client, '大滝', true);
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!D3', values: [['TRUE']] },
    ]);

    await writeUserSharedPermission(client, '大滝', false);
    expect(client.batchUpdateValues).toHaveBeenLastCalledWith([
      { range: 'users!D3', values: [['FALSE']] },
    ]);
  });

  it('adds the shared_device header in the next free column when it is missing', async () => {
    const client = makeClient([
      ['name', 'password', 'role'],
      ['八木', '111111', 'admin'],
      ['大滝', '222222', ''],
    ]);
    await writeUserSharedPermission(client, '大滝', true);
    expect(client.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'users!D1', values: [['shared_device']] },
      { range: 'users!D3', values: [['TRUE']] },
    ]);
  });

  it('throws when no user matches the given name', async () => {
    const client = makeClient([
      ['name', 'password'],
      ['八木', '111111'],
    ]);
    await expect(writeUserSharedPermission(client, '大滝', true)).rejects.toThrow(/大滝/);
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
  });
});
