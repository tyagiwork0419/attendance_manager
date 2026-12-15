import { USERS_SHEET_NAME } from './config.js';
import { columnLetter } from './google/a1.js';
import type { SheetsClient } from './google/sheets.js';

export interface UserRecord {
  name: string;
  password: string;
  role: string;
  /** 共有端末の登録・切り替えを許可されているか（管理者以外向けの個別権限）。 */
  canShare: boolean;
}

const COLUMN_NAME = 'name';
const COLUMN_PASSWORD = 'password';
const COLUMN_ROLE = 'role';
const COLUMN_SHARED_DEVICE = 'shared_device';

export const ROLE_ADMIN = 'admin';

/**
 * users シートを読み、[{name, password, role}] を返す。
 *
 * 列は見出し行の名前で解決する（列順が変わっても動作する）。role 列と shared_device 列は
 * 省略可能で、無い場合は全員 role: ''・canShare: false として扱う。
 */
export async function loadUsers(client: SheetsClient): Promise<UserRecord[]> {
  const rows = await client.getValues(USERS_SHEET_NAME);
  if (rows.length < 2) {
    return [];
  }

  const header = (rows[0] ?? []).map((h) => String(h ?? '').trim().toLowerCase());
  const nameIndex = header.indexOf(COLUMN_NAME);
  const passwordIndex = header.indexOf(COLUMN_PASSWORD);
  const roleIndex = header.indexOf(COLUMN_ROLE);
  const sharedIndex = header.indexOf(COLUMN_SHARED_DEVICE);

  if (nameIndex < 0 || passwordIndex < 0) {
    throw new Error(`${USERS_SHEET_NAME} シートに ${COLUMN_NAME} / ${COLUMN_PASSWORD} 列が必要です`);
  }

  const users: UserRecord[] = [];
  for (let i = 1; i < rows.length; i++) {
    const row = rows[i] ?? [];
    const name = String(row[nameIndex] ?? '').trim();
    if (!name) {
      continue;
    }
    const role = roleIndex < 0 ? '' : String(row[roleIndex] ?? '').trim().toLowerCase();
    const password = String(row[passwordIndex] ?? '').trim();
    const canShare = sharedIndex >= 0 && isTruthyCell(row[sharedIndex]);
    users.push({ name, password, role, canShare });
  }
  return users;
}

/** シートの真偽値セル。TRUE / 1 / はい を真とする（devices の revoked と同じ表記）。 */
function isTruthyCell(value: unknown): boolean {
  const text = String(value ?? '').trim().toUpperCase();
  return text === 'TRUE' || text === '1' || text === 'はい';
}

/** 管理者かどうか。role 列が無い・空のユーザーは一般利用者として扱う。 */
export function isAdmin(user: UserRecord | null): boolean {
  return !!user && user.role === ROLE_ADMIN;
}

/** 共有端末として登録・切り替えできるか。管理者か、個別に権限を付与されたユーザー。 */
export function canUseSharedDevice(user: UserRecord | null): boolean {
  return !!user && (isAdmin(user) || user.canShare);
}

export interface UserPermission {
  name: string;
  isAdmin: boolean;
  canShare: boolean;
}

/** 権限の一覧。管理者の設定画面に出す。パスワードは一切返さない。 */
export async function listUserPermissions(client: SheetsClient): Promise<UserPermission[]> {
  const users = await loadUsers(client);
  return users.map((u) => ({ name: u.name, isAdmin: isAdmin(u), canShare: u.canShare }));
}

export async function loadUserRecord(
  client: SheetsClient,
  name: string
): Promise<UserRecord | null> {
  const users = await loadUsers(client);
  return users.find((u) => u.name === name) ?? null;
}

/** ログイン画面に出す名前の一覧。パスワードは一切返さない。 */
export async function listUserNames(client: SheetsClient): Promise<string[]> {
  const users = await loadUsers(client);
  return users.map((u) => u.name);
}

/**
 * users シートのパスワード欄を書き換える。
 *
 * Sheets API の valueInputOption: RAW は値をそのまま文字列として保存するため、
 * GAS版のように setNumberFormat('@') で先に書式を文字列にしておく必要がない
 * （数字だけのパスワードでも先頭の0が失われない）。
 */
export async function writeUserPassword(
  client: SheetsClient,
  name: string,
  newPassword: string
): Promise<void> {
  const rows = await client.getValues(USERS_SHEET_NAME);
  const header = (rows[0] ?? []).map((h) => String(h ?? '').trim().toLowerCase());
  const nameIndex = header.indexOf(COLUMN_NAME);
  const passwordIndex = header.indexOf(COLUMN_PASSWORD);

  for (let i = 1; i < rows.length; i++) {
    const row = rows[i] ?? [];
    if (String(row[nameIndex] ?? '').trim() !== name) {
      continue;
    }
    await client.batchUpdateValues([
      {
        range: `${USERS_SHEET_NAME}!${columnLetter(passwordIndex)}${i + 1}`,
        values: [[newPassword]],
      },
    ]);
    return;
  }

  throw new Error(`ユーザーが見つかりません: ${name}`);
}

/**
 * 共有端末の権限（shared_device 列）を書き換える。
 *
 * 列が無い場合は、見出し行の右隣に見出しを追加してから書く。
 */
export async function writeUserSharedPermission(
  client: SheetsClient,
  name: string,
  allowed: boolean
): Promise<void> {
  const rows = await client.getValues(USERS_SHEET_NAME);
  const header = (rows[0] ?? []).map((h) => String(h ?? '').trim().toLowerCase());
  const nameIndex = header.indexOf(COLUMN_NAME);

  let rowNumber = -1;
  for (let i = 1; i < rows.length; i++) {
    if (String((rows[i] ?? [])[nameIndex] ?? '').trim() === name) {
      rowNumber = i + 1;
      break;
    }
  }
  if (rowNumber < 0) {
    throw new Error(`ユーザーが見つかりません: ${name}`);
  }

  const updates: { range: string; values: unknown[][] }[] = [];
  let sharedIndex = header.indexOf(COLUMN_SHARED_DEVICE);
  if (sharedIndex < 0) {
    sharedIndex = header.length;
    updates.push({
      range: `${USERS_SHEET_NAME}!${columnLetter(sharedIndex)}1`,
      values: [[COLUMN_SHARED_DEVICE]],
    });
  }
  updates.push({
    range: `${USERS_SHEET_NAME}!${columnLetter(sharedIndex)}${rowNumber}`,
    values: [[allowed ? 'TRUE' : 'FALSE']],
  });
  await client.batchUpdateValues(updates);
}
