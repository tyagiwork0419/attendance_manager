import type { SheetsClient } from '../google/sheets.js';
import { fail, ok, type ActionResult } from '../result.js';
import { loadUserRecord } from '../users.js';
import { verifyAdmin } from './adminSettings.js';

export interface InviteCredentials {
  user: string;
  password: string;
}

/**
 * 招待文に入れる、対象ユーザーの名前と今のパスワードを返す。管理者のみ。
 *
 * パスワードは書き換えない。仮パスワードを発行する方式だと、すでに使っている
 * 人へ誤って招待したときに、その人のパスワードが勝手に変わってしまうため。
 */
export async function getInviteCredentials(
  client: SheetsClient,
  args: { name?: unknown; password?: unknown; target?: unknown },
  actor?: string
): Promise<ActionResult<InviteCredentials>> {
  const verified = await verifyAdmin(client, args, '管理者のみ招待できます', actor);
  if ('error' in verified) {
    return verified.error;
  }

  const target = typeof args.target === 'string' ? args.target : '';
  const record = target ? await loadUserRecord(client, target) : null;
  if (!record) {
    return fail('ユーザーが見つかりません', 'user_not_found');
  }

  return ok({ user: record.name, password: record.password });
}
