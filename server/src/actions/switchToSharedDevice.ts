import type { ResolvedDevice } from '../devices.js';
import { setDeviceOwner } from '../devices.js';
import type { SheetsClient } from '../google/sheets.js';
import { canUseSharedDevice, loadUserRecord } from '../users.js';
import { fail, ok, type ActionResult } from '../result.js';

export interface SwitchToSharedDeviceResult {
  user: string;
  shared: boolean;
}

/**
 * この端末を共有端末にする。パスワードは求めない。
 *
 * 端末の持ち主が、共有端末の権限を持つ人（管理者か、権限を付与された人）である
 * ことが確認になる。個人の端末に戻すときは、`updateDeviceOwner` がその人の
 * パスワードで本人確認する。
 */
export async function switchToSharedDevice(
  client: SheetsClient,
  device: ResolvedDevice,
  deviceTokenHash: string
): Promise<ActionResult<SwitchToSharedDeviceResult>> {
  const record = device.user ? await loadUserRecord(client, device.user) : null;
  if (!canUseSharedDevice(record)) {
    return fail('共有端末への変更は権限のある人のみ行えます', 'admin_required');
  }

  const updated = await setDeviceOwner(client, deviceTokenHash, '');
  if (!updated) {
    return fail('この端末は登録されていません', 'device_unauthorized');
  }

  return ok({ user: '', shared: true });
}
