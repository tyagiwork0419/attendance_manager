import { describe, expect, it, vi } from 'vitest';
import { dispatch, type DispatchServices } from '../src/dispatch.js';
import { sha256Hex, signSessionToken } from '../src/crypto.js';
import type { SheetsClient } from '../src/google/sheets.js';
import type { DriveClient } from '../src/google/drive.js';
import type { CalendarClient } from '../src/google/calendar.js';
import { currentJstYear } from '../src/actions/getEvents.js';
import { HOLIDAY_HEADER, makeHolidaySheet } from './helpers/holidaySheet.js';
import { MonthSheetCache } from '../src/monthSheetCache.js';

const SECRET = 'test-secret';

const USERS = [
  ['name', 'password', 'role'],
  ['八木', '111111', 'admin'],
  ['大滝', '222222', ''],
];

const DEVICE_HEADER = ['token_hash', 'user', 'label', 'created', 'last_used', 'revoked'];

function makeUsersClient(deviceRows: string[][] = [DEVICE_HEADER]): SheetsClient {
  return {
    getValues: vi.fn(async (range: string) => {
      if (range === 'devices') return deviceRows;
      if (range.startsWith('settings')) return [];
      return USERS;
    }),
    batchUpdateValues: vi.fn(async () => {}),
    appendValues: vi.fn(async () => {}),
    ensureSheetWithHeader: vi.fn(async () => {}),
    listSheetNames: vi.fn(async () => []),
    ensureSheetCopiedFrom: vi.fn(async () => {}),
  };
}

function makeServices(overrides: Partial<DispatchServices> = {}): DispatchServices {
  const drive: DriveClient = {
    findFileInFolder: vi.fn(async () => 'year-id'),
    listFileNamesInFolder: vi.fn(async () => []),
    copyFile: vi.fn(async () => 'year-id'),
  };
  const calendar: CalendarClient = { listEvents: vi.fn(async () => []) };

  return {
    usersClient: makeUsersClient(),
    drive,
    calendar,
    sheetsFactory: vi.fn(() => makeUsersClient()),
    sessionSecret: SECRET,
    ...overrides,
  };
}

describe('dispatch: malformed requests', () => {
  it('returns empty_request for an empty body', async () => {
    const result = await dispatch('', makeServices());
    expect(result).toEqual({ ok: false, error: 'リクエストが空です', code: 'empty_request' });
  });

  it('returns empty_request for unparsable JSON', async () => {
    const result = await dispatch('not json', makeServices());
    expect(result).toEqual({ ok: false, error: 'リクエストが空です', code: 'empty_request' });
  });

  it('returns no_action when action is missing', async () => {
    const result = await dispatch(JSON.stringify({}), makeServices());
    expect(result).toEqual({
      ok: false,
      error: 'action が指定されていません',
      code: 'no_action',
    });
  });

  it('returns unknown_action for an unrecognized action', async () => {
    const result = await dispatch(JSON.stringify({ action: 'doSomethingElse' }), makeServices());
    expect(result).toEqual({
      ok: false,
      error: '不明な action です: doSomethingElse',
      code: 'unknown_action',
    });
  });
});

describe('dispatch: public actions (no device token needed)', () => {
  it('getUsers returns names only', async () => {
    const result = await dispatch(JSON.stringify({ action: 'getUsers' }), makeServices());
    expect(result).toEqual({ ok: true, result: ['八木', '大滝'] });
  });

  it('login issues a valid session token', async () => {
    const services = makeServices();
    const result = await dispatch(
      JSON.stringify({ action: 'login', name: '八木', password: '111111' }),
      services
    );
    expect(result.ok).toBe(true);
  });

  it('registerDevice works without any prior device token', async () => {
    const services = makeServices();
    const result = await dispatch(
      JSON.stringify({
        action: 'registerDevice',
        name: '大滝',
        password: '222222',
        label: '',
        shared: false,
      }),
      services
    );
    expect(result.ok).toBe(true);
  });
});

describe('dispatch: device actions require a registered device token', () => {
  it('rejects with device_unauthorized when no/invalid deviceToken is given', async () => {
    const result = await dispatch(
      JSON.stringify({ action: 'getSettings', deviceToken: 'not-registered' }),
      makeServices()
    );
    expect(result).toEqual({
      ok: false,
      error: 'この端末は登録されていません',
      code: 'device_unauthorized',
    });
  });

  it('succeeds with a valid deviceToken', async () => {
    const token = 'valid-token';
    const services = makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(token), '八木', '', '', '', 'FALSE'],
      ]),
    });

    const result = await dispatch(
      JSON.stringify({ action: 'getSettings', deviceToken: token }),
      services
    );
    expect(result.ok).toBe(true);
  });

  it('rejects a revoked device', async () => {
    const token = 'revoked-token';
    const services = makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(token), '八木', '', '', '', 'TRUE'],
      ]),
    });
    const result = await dispatch(
      JSON.stringify({ action: 'getSettings', deviceToken: token }),
      services
    );
    expect(result).toEqual({
      ok: false,
      error: 'この端末は登録されていません',
      code: 'device_unauthorized',
    });
  });
});

describe('dispatch: personal actions require own-device or a matching session', () => {
  const token = 'personal-token';

  function servicesWithDevice(owner: string) {
    return makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(token), owner, '', '', '', 'FALSE'],
      ]),
    });
  }

  it('allows opening your own name from your own personal device without a session token', async () => {
    const services = servicesWithDevice('八木');
    const result = await dispatch(
      JSON.stringify({
        action: 'selectByName',
        deviceToken: token,
        parameters: { fileName: '2026年', sheetName: '8月', name: '八木' },
      }),
      services
    );
    expect(result.ok).toBe(true);
  });

  it('rejects opening someone else\'s name from a personal device with no session', async () => {
    const services = servicesWithDevice('八木');
    const result = await dispatch(
      JSON.stringify({
        action: 'selectByName',
        deviceToken: token,
        parameters: { fileName: '2026年', sheetName: '8月', name: '大滝' },
      }),
      services
    );
    expect(result).toEqual({ ok: false, error: '本人確認が必要です', code: 'unauthorized' });
  });

  it('rejects a shared device (empty owner) with no session', async () => {
    const services = servicesWithDevice('');
    const result = await dispatch(
      JSON.stringify({
        action: 'selectByName',
        deviceToken: token,
        parameters: { fileName: '2026年', sheetName: '8月', name: '八木' },
      }),
      services
    );
    expect(result).toEqual({ ok: false, error: '本人確認が必要です', code: 'unauthorized' });
  });

  it('allows a shared device with a session token matching the target name', async () => {
    const services = servicesWithDevice('');
    const session = signSessionToken({ name: '八木', ttlSeconds: 3600 }, SECRET);
    const result = await dispatch(
      JSON.stringify({
        action: 'selectByName',
        deviceToken: token,
        token: session,
        parameters: { fileName: '2026年', sheetName: '8月', name: '八木' },
      }),
      services
    );
    expect(result.ok).toBe(true);
  });

  it('rejects a session token for a different name than the target', async () => {
    const services = servicesWithDevice('');
    const session = signSessionToken({ name: '大滝', ttlSeconds: 3600 }, SECRET);
    const result = await dispatch(
      JSON.stringify({
        action: 'selectByName',
        deviceToken: token,
        token: session,
        parameters: { fileName: '2026年', sheetName: '8月', name: '八木' },
      }),
      services
    );
    expect(result).toEqual({ ok: false, error: '本人確認が必要です', code: 'unauthorized' });
  });
});

describe('dispatch: account actions', () => {
  const token = 'account-token';

  function servicesWithDevice() {
    return makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(token), '八木', '', '', '', 'FALSE'],
      ]),
    });
  }

  it('changePassword still requires a registered device token', async () => {
    const result = await dispatch(
      JSON.stringify({
        action: 'changePassword',
        deviceToken: 'not-registered',
        name: '八木',
        currentPassword: '111111',
        newPassword: '222222',
      }),
      makeServices()
    );
    expect(result).toEqual({
      ok: false,
      error: 'この端末は登録されていません',
      code: 'device_unauthorized',
    });
  });

  it('routes updateSettings to the admin-gated handler', async () => {
    const services = servicesWithDevice();
    const result = await dispatch(
      JSON.stringify({
        action: 'updateSettings',
        deviceToken: token,
        name: '大滝', // not an admin
        password: '222222',
        settings: { standardWorkHoursPerDay: 7 },
      }),
      services
    );
    expect(result).toEqual({
      ok: false,
      error: '管理者のみ設定を変更できます',
      code: 'admin_required',
    });
  });
  it('getInviteCredentials requires a registered device token', async () => {
    const result = await dispatch(
      JSON.stringify({
        action: 'getInviteCredentials',
        deviceToken: 'not-registered',
        name: '八木',
        password: '111111',
        target: '大滝',
      }),
      makeServices()
    );
    expect(result).toEqual({
      ok: false,
      error: 'この端末は登録されていません',
      code: 'device_unauthorized',
    });
  });

  it('routes getInviteCredentials to the admin-gated handler', async () => {
    const result = await dispatch(
      JSON.stringify({
        action: 'getInviteCredentials',
        deviceToken: token,
        name: '八木',
        password: '111111',
        target: '大滝',
      }),
      servicesWithDevice()
    );
    expect(result).toEqual({ ok: true, result: { user: '大滝', password: '222222' } });
  });

  it('refuses getInviteCredentials from a non-admin', async () => {
    const result = await dispatch(
      JSON.stringify({
        action: 'getInviteCredentials',
        deviceToken: token,
        name: '大滝',
        password: '222222',
        target: '八木',
      }),
      servicesWithDevice()
    );
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('getDeviceInfo requires a registered device token', async () => {
    const result = await dispatch(
      JSON.stringify({ action: 'getDeviceInfo', deviceToken: 'not-registered' }),
      makeServices()
    );
    expect(result).toMatchObject({ ok: false, code: 'device_unauthorized' });
  });

  it('getDeviceInfo returns the owner and whether the owner is an admin', async () => {
    const result = await dispatch(
      JSON.stringify({ action: 'getDeviceInfo', deviceToken: token }),
      servicesWithDevice() // 端末の持ち主は管理者の八木
    );
    expect(result).toEqual({
      ok: true,
      result: { user: '八木', isAdmin: true, canShare: true },
    });
  });

  it('shared-device permission actions require a registered device token', async () => {
    for (const action of ['getSharedDevicePermissions', 'setSharedDevicePermission']) {
      const result = await dispatch(
        JSON.stringify({
          action,
          deviceToken: 'not-registered',
          name: '八木',
          password: '111111',
          target: '大滝',
          allowed: true,
        }),
        makeServices()
      );
      expect(result).toMatchObject({ ok: false, code: 'device_unauthorized' });
    }
  });

  it('routes setSharedDevicePermission to the admin-gated handler', async () => {
    const result = await dispatch(
      JSON.stringify({
        action: 'setSharedDevicePermission',
        deviceToken: token,
        name: '大滝', // not an admin
        password: '222222',
        target: '大滝',
        allowed: true,
      }),
      servicesWithDevice()
    );
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });
});

describe('dispatch: unexpected errors', () => {
  it('are caught and reported as internal_error without leaking details', async () => {
    const services = makeServices({
      usersClient: {
        ...makeUsersClient(),
        getValues: vi.fn(async () => {
          throw new Error('boom: something sensitive');
        }),
      },
    });

    const result = await dispatch(JSON.stringify({ action: 'getUsers' }), services);
    expect(result).toEqual({ ok: false, error: 'サーバー内部エラー', code: 'internal_error' });
  });
});

describe('dispatch: admin actions without a password', () => {
  const deviceToken = 'admin-device-token';

  function servicesWithOwner(owner: string) {
    return makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(deviceToken), owner, '', '', '', 'FALSE'],
      ]),
    });
  }

  const read = (extra: Record<string, unknown> = {}) =>
    JSON.stringify({ action: 'getAdminSettings', deviceToken, ...extra });

  it('allows an admin-owned device to open settings without a password', async () => {
    const result = await dispatch(read(), servicesWithOwner('八木'));
    expect(result.ok).toBe(true);
  });

  it('allows an admin session on a shared device to open settings without a password', async () => {
    const session = signSessionToken({ name: '八木', ttlSeconds: 600 }, SECRET);
    const result = await dispatch(read({ token: session }), servicesWithOwner(''));
    expect(result.ok).toBe(true);
  });

  it('refuses a shared device with no session', async () => {
    const result = await dispatch(read(), servicesWithOwner(''));
    expect(result).toMatchObject({ ok: false, code: 'unauthorized' });
  });

  it('refuses an ordinary owner even if the client claims to be an admin by name', async () => {
    const result = await dispatch(read({ name: '八木' }), servicesWithOwner('大滝'));
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('refuses an invalid session token on a shared device', async () => {
    const result = await dispatch(read({ token: 'forged' }), servicesWithOwner(''));
    expect(result).toMatchObject({ ok: false, code: 'unauthorized' });
  });

  it('prefers the session over the device owner', async () => {
    // 管理者の端末でも、本人確認済みの一般ユーザーのセッションで来たら一般として扱う。
    const session = signSessionToken({ name: '大滝', ttlSeconds: 600 }, SECRET);
    const result = await dispatch(read({ token: session }), servicesWithOwner('八木'));
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });

  it('applies the same rule to getInviteCredentials', async () => {
    const body = (owner: string) =>
      dispatch(
        JSON.stringify({ action: 'getInviteCredentials', deviceToken, target: '大滝' }),
        servicesWithOwner(owner)
      );
    expect(await body('八木')).toEqual({
      ok: true,
      result: { user: '大滝', password: '222222' },
    });
    expect(await body('大滝')).toMatchObject({ ok: false, code: 'admin_required' });
  });
});

describe('dispatch: switchToSharedDevice', () => {
  const deviceToken = 'switch-token';

  it('requires a registered device token', async () => {
    const result = await dispatch(
      JSON.stringify({ action: 'switchToSharedDevice', deviceToken: 'not-registered' }),
      makeServices()
    );
    expect(result).toMatchObject({ ok: false, code: 'device_unauthorized' });
  });

  it('turns an admin-owned device into a shared device', async () => {
    const usersClient = makeUsersClient([
      DEVICE_HEADER,
      [sha256Hex(deviceToken), '八木', '', '', '', 'FALSE'],
    ]);
    const result = await dispatch(
      JSON.stringify({ action: 'switchToSharedDevice', deviceToken }),
      makeServices({ usersClient })
    );
    expect(result).toEqual({ ok: true, result: { user: '', shared: true } });
    expect(usersClient.batchUpdateValues).toHaveBeenCalledWith([
      { range: 'devices!B2', values: [['']] },
    ]);
  });

  it('refuses an ordinary owner', async () => {
    const result = await dispatch(
      JSON.stringify({ action: 'switchToSharedDevice', deviceToken }),
      makeServices({
        usersClient: makeUsersClient([
          DEVICE_HEADER,
          [sha256Hex(deviceToken), '大滝', '', '', '', 'FALSE'],
        ]),
      })
    );
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
  });
});

describe('dispatch: holidays', () => {
  const deviceToken = 'holiday-device';
  const year = currentJstYear();

  function servicesFor(owner: string, holidayRows?: string[][]) {
    const sheet = makeHolidaySheet(holidayRows, {
      users: USERS,
      devices: [DEVICE_HEADER, [sha256Hex(deviceToken), owner, '', '', '', 'FALSE']],
    });
    const fetchNationalHolidays = vi.fn(async () => [
      { date: `${year}/01/01`, name: '元日' },
    ]);
    return { sheet, fetchNationalHolidays, services: makeServices({ usersClient: sheet, fetchNationalHolidays }) };
  }

  const send = (action: string, extra: Record<string, unknown> = {}, token = deviceToken) =>
    JSON.stringify({ action, deviceToken: token, ...extra });

  it('refuses every holiday admin action from an unregistered device', async () => {
    const { services } = servicesFor('八木', [HOLIDAY_HEADER]);
    for (const action of ['getHolidayList', 'addCompanyHolidays', 'deleteHoliday', 'importNationalHolidays']) {
      expect(await dispatch(send(action, { year, startDate: `${year}/01/01` }, 'not-registered'), services)).toMatchObject({
        ok: false,
        code: 'device_unauthorized',
      });
    }
  });

  it('lets an admin-owned device add and list company holidays without a password', async () => {
    const { services } = servicesFor('八木', [HOLIDAY_HEADER]);

    const added = await dispatch(
      send('addCompanyHolidays', {
        startDate: `${year}/05/03`,
        endDate: `${year}/05/05`,
        holidayName: 'ゴールデンウィーク',
      }),
      services
    );
    expect(added).toEqual({ ok: true, result: { added: 3 } });

    const listed = await dispatch(send('getHolidayList', { year }), services);
    expect(listed.ok && (listed.result as unknown[]).length).toBe(3);
  });

  it('refuses an ordinary owner and ignores a claimed admin name', async () => {
    const { sheet, services } = servicesFor('大滝', [HOLIDAY_HEADER]);
    const result = await dispatch(
      send('addCompanyHolidays', { name: '八木', startDate: `${year}/05/03`, holidayName: 'x' }),
      services
    );
    expect(result).toMatchObject({ ok: false, code: 'admin_required' });
    expect(sheet.holidayRows()).toEqual([HOLIDAY_HEADER]);
  });

  it('serves getEvents from the holidays sheet, filling the current year from the injected source', async () => {
    const { sheet, fetchNationalHolidays, services } = servicesFor('大滝', [HOLIDAY_HEADER]);
    const result = await dispatch(send('getEvents'), services);

    expect(result).toEqual({ ok: true, result: [{ date: `${year}/01/01 00:00:00`, name: '元日' }] });
    expect(fetchNationalHolidays).toHaveBeenCalledTimes(1);
    expect(sheet.holidayRows()).toHaveLength(2);
  });
});

describe('dispatch: month sheet cache', () => {
  const token = 'cache-token';
  const request = (deviceToken: string) =>
    JSON.stringify({
      action: 'selectByDate',
      deviceToken,
      parameters: { fileName: '2026年', sheetName: '8月', dateTime: '2026/08/31 00:00:00' },
    });

  it('looks the year file up once across requests, but checks the device every time', async () => {
    const usersClient = makeUsersClient([
      DEVICE_HEADER,
      [sha256Hex(token), '八木', '', '', '', 'FALSE'],
    ]);
    const services = makeServices({ usersClient, monthSheetCache: new MonthSheetCache() });

    expect((await dispatch(request(token), services)).ok).toBe(true);
    expect((await dispatch(request(token), services)).ok).toBe(true);

    expect(services.drive.findFileInFolder).toHaveBeenCalledTimes(1);
    const deviceReads = (usersClient.getValues as ReturnType<typeof vi.fn>).mock.calls.filter(
      ([range]) => range === 'devices'
    );
    expect(deviceReads).toHaveLength(2);
  });

  it('rejects a revoked device on the second request even though the sheets are cached', async () => {
    const rows = [DEVICE_HEADER, [sha256Hex(token), '八木', '', '', '', 'FALSE']];
    const services = makeServices({
      usersClient: makeUsersClient(rows),
      monthSheetCache: new MonthSheetCache(),
    });

    expect((await dispatch(request(token), services)).ok).toBe(true);
    rows[1] = [sha256Hex(token), '八木', '', '', '', 'TRUE'];
    expect(await dispatch(request(token), services)).toEqual({
      ok: false,
      error: 'この端末は登録されていません',
      code: 'device_unauthorized',
    });
  });

  it('does not cache anything when the services have no cache', async () => {
    const services = makeServices({
      usersClient: makeUsersClient([
        DEVICE_HEADER,
        [sha256Hex(token), '八木', '', '', '', 'FALSE'],
      ]),
    });

    await dispatch(request(token), services);
    await dispatch(request(token), services);

    expect(services.drive.findFileInFolder).toHaveBeenCalledTimes(2);
  });
});
