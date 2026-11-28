// Trinity Siege 週次チャレンジ API（Cloudflare Workers Free + D1）
import type { Env } from "./env";
import { ApiError } from "./errors";
import { route } from "./router";
import { rollover, ensureCurrentWeek } from "./weeks";

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    try {
      return await route(req, env);
    } catch (e) {
      if (e instanceof ApiError) return e.toResponse();
      console.error("INTERNAL", e instanceof Error ? e.stack ?? e.message : String(e));
      return new ApiError("INTERNAL").toResponse();
    }
  },

  async scheduled(controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    ctx.waitUntil(
      (async () => {
        await rollover(env, controller.scheduledTime);
        await ensureCurrentWeek(env, controller.scheduledTime);
      })(),
    );
  },
} satisfies ExportedHandler<Env>;
