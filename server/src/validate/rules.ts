// 同梱ルールデータ（sync-rules.mjs が data/ からコピー）
import unitsJson from "../rules/units.json";
import towersJson from "../rules/towers.json";
import leadersJson from "../rules/leaders.json";
import rulesJson from "../rules/rules.json";
import master01 from "../rules/master_01.json";
import { RULES_HASH } from "../rules/rulesVersion";
import type { Env } from "../env";

export interface Placement {
  unit: string;
  x: number; // マスの列 0..17（DESIGN §3.2）
  y: number; // マスの行 0..12（自陣基準。0 がメイン側）
}
export interface Lineup {
  leaderId: string;
  deck: string[];
  rounds: Placement[][];
}

interface UnitJ { id: string; cost: number; footprintW?: number; footprintH?: number }
interface TowerJ { id: string; kind: string; hp: number }
interface LeaderJ { id: string; enabled: boolean; allowedUnitIds: string[]; sideTowerId: string; centerTowerId: string; mainTowerId: string }

export const UNITS: Map<string, UnitJ> = new Map((unitsJson as { units: UnitJ[] }).units.map((u) => [u.id, u]));
export const TOWERS: Map<string, TowerJ> = new Map((towersJson as { towers: TowerJ[] }).towers.map((t) => [t.id, t]));
export const LEADERS: Map<string, LeaderJ> = new Map((leadersJson as { leaders: LeaderJ[] }).leaders.map((l) => [l.id, l]));
export const ROUND_COSTS: number[] = (rulesJson as { roundCosts: number[] }).roundCosts;

export const INITIAL_CHAMPION: Lineup = {
  leaderId: (master01 as { leaderId: string }).leaderId,
  deck: (master01 as { deck: string[] }).deck,
  rounds: (master01 as { rounds: Placement[][] }).rounds,
};
export const INITIAL_CHAMPION_NAME = "Trinity Siege";

export const rulesVersion = (env: Env): string => `${env.RULES_CODE_VERSION}-${RULES_HASH}`;

/** リーダーのタワー最大 HP（T0 左サイド, T1 中央, T2 右サイド, T3 メイン） */
export function towerMaxHp(leaderId: string): number[] | null {
  const l = LEADERS.get(leaderId);
  if (!l) return null;
  const side = TOWERS.get(l.sideTowerId)?.hp;
  const center = TOWERS.get(l.centerTowerId)?.hp;
  const main = TOWERS.get(l.mainTowerId)?.hp;
  if (side == null || center == null || main == null) return null;
  return [side, center, side, main];
}
