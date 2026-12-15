import { describe, expect, it, vi } from 'vitest';
import type { SheetsClient } from '../src/google/sheets.js';
import { getInviteCredentials } from '../src/actions/getInviteCredentials.js';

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

describe('getInviteCredentials', () => {
  it('returns the target user name and current password for an admin', async () => {
    const client = makeClient(USERS);
    const result = await getInviteCredentials(client, {
      name: '八木',
      password: '111111',
      target: '大滝',
    });
    expect(result).toEqual({ ok: true, result: { user: '大滝', password: '222222' } });
  });

  it('never writes to the sheet', async () => {
    const client = makeClient(USERS);
    await getInviteCredentials(client, { name: '八木', password: '111111', target: '大滝' });
    expect(client.batchUpdateValues).not.toHaveBeenCalled();
    expect(client.appendValues).not.toHaveBeenCalled();
  });

  it('rejects a non-admin', async () => {
    const result = await getInviteCredentials(makeClient(USERS), {
      name: '大滝',
      password: '222222',
      target: '八木',
    });
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('rejects a wrong admin password without revealing anything', async () => {
    const result = await getInviteCredentials(makeClient(USERS), {
      name: '八木',
      password: 'wrong',
      target: '大滝',
    });
    expect(result).toMatchObject({ ok: false, code: 'invalid_credentials' });
    expect(JSON.stringify(result)).not.toContain('222222');
  });

  it('rejects a target that is not in the users sheet', async () => {
    const result = await getInviteCredentials(makeClient(USERS), {
      name: '八木',
      password: '111111',
      target: '存在しない人',
    });
    expect(result).toMatchObject({ ok: false, code: 'user_not_found' });
  });

  it('rejects a missing target', async () => {
    const result = await getInviteCredentials(makeClient(USERS), {
      name: '八木',
      password: '111111',
    });
    expect(result).toMatchObject({ ok: false, code: 'user_not_found' });
  });
});

describe('getInviteCredentials without a password', () => {
  it('works for a server-verified admin actor', async () => {
    const result = await getInviteCredentials(makeClient(USERS), { target: '大滝' }, '八木');
    expect(result).toEqual({ ok: true, result: { user: '大滝', password: '222222' } });
  });

  it('rejects a non-admin actor and never reveals a password', async () => {
    const result = await getInviteCredentials(makeClient(USERS), { target: '八木' }, '大滝');
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(JSON.stringify(result)).not.toContain('111111');
  });
});
