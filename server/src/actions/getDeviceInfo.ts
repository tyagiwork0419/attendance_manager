import type { ResolvedDevice } from '../devices.js';
import type { SheetsClient } from '../google/sheets.js';
import { canUseSharedDevice, isAdmin, loadUserRecord } from '../users.js';

export interface DeviceInfo {
  /** 端末の持ち主。共有端末なら空文字。 */
  user: string;
  /** 持ち主が管理者か。共有端末や、シートから消えた持ち主は false。 */
  isAdmin: boolean;
  /** 共有端末として登録・切り替えできるか（管理者か、権限を付与された人）。 */
  canShare: boolean;
}

/**
 * この端末の持ち主と、その人が管理者かどうかを返す。
 *
 * アプリが「設定」メニューを出すかどうかの表示にだけ使う。権限の判定は、
 * 設定の変更時にサーバーが管理者のパスワードで行うので、ここでは行わない。
 */
export async function getDeviceInfo(
  client: SheetsClient,
  device: ResolvedDevice
): Promise<DeviceInfo> {
  if (!device.user) {
    return { user: '', isAdmin: false, canShare: false };
  }
  const record = await loadUserRecord(client, device.user);
  return { user: device.user, isAdmin: isAdmin(record), canShare: canUseSharedDevice(record) };
}
