/**
 * 年ファイルのスプレッドシート ID と、月シートが有ることを、短い間だけ覚える。
 *
 * 打刻のたびに行っていた「Drive で年ファイルを探す」「月シートが有るか確かめる」は、
 * 日々ほとんど変わらないので、同じサーバーのインスタンスが続く間は省く。
 * 端末の認証は覚えない（毎回 devices シートを読む）ので、失効は今までどおり即座に効く。
 *
 * 覚えるのは成功した結果だけで、失敗は覚えない。期限（TTL）が過ぎたら忘れる。
 */
export const DEFAULT_TTL_MS = 10 * 60 * 1000;

export class MonthSheetCache {
  private readonly years = new Map<string, { id: string; at: number }>();
  private readonly months = new Map<string, number>();

  constructor(
    private readonly ttlMs: number = DEFAULT_TTL_MS,
    private readonly now: () => number = Date.now
  ) {}

  private fresh(at: number): boolean {
    return this.now() - at <= this.ttlMs;
  }

  getYearId(fileName: string): string | undefined {
    const entry = this.years.get(fileName);
    if (!entry) {
      return undefined;
    }
    if (!this.fresh(entry.at)) {
      this.years.delete(fileName);
      return undefined;
    }
    return entry.id;
  }

  setYearId(fileName: string, id: string): void {
    this.years.set(fileName, { id, at: this.now() });
  }

  hasMonth(fileName: string, sheetName: string): boolean {
    const key = monthKey(fileName, sheetName);
    const at = this.months.get(key);
    if (at === undefined) {
      return false;
    }
    if (!this.fresh(at)) {
      this.months.delete(key);
      return false;
    }
    return true;
  }

  setMonth(fileName: string, sheetName: string): void {
    this.months.set(monthKey(fileName, sheetName), this.now());
  }

  /** 年ファイルが見つからなくなったときなどに、その年の覚えを捨てる。 */
  forgetYear(fileName: string): void {
    this.years.delete(fileName);
    const prefix = `${fileName}\u0000`;
    for (const key of [...this.months.keys()]) {
      if (key.startsWith(prefix)) {
        this.months.delete(key);
      }
    }
  }
}

function monthKey(fileName: string, sheetName: string): string {
  return `${fileName}\u0000${sheetName}`;
}
