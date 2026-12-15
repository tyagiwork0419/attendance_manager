import type { SheetsClient } from '../google/sheets.js';
import { fail, ok, type ActionResult } from '../result.js';
import {
  isAdmin,
  listUserPermissions,
  loadUserRecord,
  writeUserSharedPermission,
  type UserPermission,
} from '../users.js';
import { verifyAdmin } from './adminSettings.js';

/**
 * 共有端末の権限の一覧を返す。管理者のみ。パスワードは含めない。
 */
export async function getSharedDevicePermissions(
  client: SheetsClient,
  args: { name?: unknown; password?: unknown },
  actor?: string
): Promise<ActionResult<UserPermission[]>> {
  const verified = await verifyAdmin(client, args, '管理者のみ利用できます', actor);
  if ('error' in verified) {
    return verified.error;
  }
  return ok(await listUserPermissions(client));
}

/**
 * ユーザーに共有端末の権限を付与・解除する。管理者のみ。
 *
 * 権限があると、そのユーザーも共有端末として端末を登録・切り替えできる。
 * 管理者は常に権限を持つので、管理者を対象にした変更は受け付けない。
 */
export async function setSharedDevicePermission(
  client: SheetsClient,
  args: { name?: unknown; password?: unknown; target?: unknown; allowed?: unknown },
  actor?: string
): Promise<ActionResult<{ name: string; canShare: boolean }>> {
  const verified = await verifyAdmin(client, args, '管理者のみ権限を付与できます', actor);
  if ('error' in verified) {
    return verified.error;
  }

  if (typeof args.allowed !== 'boolean') {
    return fail('allowed は true か false で指定してください', 'invalid_request');
  }

  const target = typeof args.target === 'string' ? args.target : '';
  const record = target ? await loadUserRecord(client, target) : null;
  if (!record) {
    return fail('ユーザーが見つかりません', 'user_not_found');
  }
  if (isAdmin(record)) {
    return fail('管理者は常に権限があります', 'invalid_target');
  }

  await writeUserSharedPermission(client, record.name, args.allowed);
  return ok({ name: record.name, canShare: args.allowed });
}
