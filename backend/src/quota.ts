import { DurableObject } from "cloudflare:workers";

/** Names of counters and the most each may reach in a day. */
export type Limits = Record<string, number>;

/** Counts pictures per day. One instance handles every request, so counts cannot be raced past. */
export class Quota extends DurableObject {
  constructor(ctx: DurableObjectState, env: unknown) {
    super(ctx, env as never);
    ctx.storage.sql.exec("CREATE TABLE IF NOT EXISTS used (day TEXT, name TEXT, n INTEGER, PRIMARY KEY (day, name))");
  }

  /** Counts one picture against every limit, or against none and returns the name of the full one. */
  take(day: string, limits: Limits): string | null {
    const sql = this.ctx.storage.sql;
    sql.exec("DELETE FROM used WHERE day < ?", day);   // nothing older than today is kept
    for (const [name, most] of Object.entries(limits)) {
      const row = sql.exec<{ n: number }>("SELECT n FROM used WHERE day = ? AND name = ?", day, name).toArray()[0];
      if ((row?.n ?? 0) >= most) return name.split(":")[0];
    }
    for (const name of Object.keys(limits)) {
      sql.exec("INSERT INTO used VALUES (?, ?, 1) ON CONFLICT (day, name) DO UPDATE SET n = n + 1", day, name);
    }
    return null;
  }

  giveBack(day: string, names: string[]): void {
    for (const name of names) this.ctx.storage.sql.exec("UPDATE used SET n = n - 1 WHERE day = ? AND name = ? AND n > 0", day, name);
  }
}
