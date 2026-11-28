// C0_FORMAT：zod スキーマ（未知のキーは拒否）
import { z } from "zod";

export const placementSchema = z.object({
  unit: z.string().min(1).max(32),
  lane: z.number().int(),
  row: z.number().int(),
}).strict();

export const resultSchema = z.object({
  winner: z.enum(["A", "B", "draw"]),
  reason: z.enum(["main", "towers", "sudden", "draw"]),
  destroyed: z.tuple([z.number().int(), z.number().int()]),
  towerHp: z.tuple([
    z.tuple([z.number().int(), z.number().int(), z.number().int(), z.number().int()]),
    z.tuple([z.number().int(), z.number().int(), z.number().int(), z.number().int()]),
  ]),
  ticks: z.number().int(),
  eventsHash: z.string().max(128),
}).strict();
export type RoundResult = z.infer<typeof resultSchema>;

export const registerSchema = z.object({
  saveId: z.string().regex(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i),
  displayName: z.string().max(200),
}).strict();

export const renameSchema = z.object({ displayName: z.string().max(200) }).strict();

export const startSchema = z.object({
  rulesVersion: z.string().max(64),
  leaderId: z.string().max(64),
  deck: z.array(z.string().max(32)).max(10),
}).strict();

export const completeSchema = z.object({
  placements: z.array(placementSchema).max(200),
  result: resultSchema,
}).strict();

export const submitSchema = z.object({
  attemptId: z.string().max(64),
  weekId: z.string().max(16),
  rulesVersion: z.string().max(64),
}).strict();

export const verifySchema = z.object({
  rulesVersion: z.string().max(64),
  rounds: z.array(z.object({ index: z.number().int(), result: resultSchema }).strict()).length(5),
}).strict();

export const banSchema = z.object({ banned: z.boolean() }).strict();
export const entryStatusSchema = z.object({ status: z.enum(["ok", "suspect"]) }).strict();
export const lineupSchema = z.object({
  leaderId: z.string(),
  deck: z.array(z.string()).length(5),
  rounds: z.array(z.array(placementSchema).max(40)).length(5),
  name: z.string().max(40).optional(),
}).passthrough();
export const championSchema = z.union([
  z.object({ entryId: z.string() }).strict(),
  z.object({ lineup: lineupSchema }).strict(),
]);
