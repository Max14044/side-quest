// Side Quest: manda una notifica push agli altri telefoni della stessa coppia.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const PUBLIC_KEY = "BFoa95VK1PR7lbtyywK-hqlOtbdyY8a__Y0nMl7iTCGsJntRQ1e2H4VoOaYkSNYNmY3XcYjVhLA8vwWc9bcIabQ";
webpush.setVapidDetails("https://max14044.github.io/side-quest/", PUBLIC_KEY, Deno.env.get("VAPID_PRIVATE")!);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (o: unknown, status = 200) =>
    new Response(JSON.stringify(o), { status, headers: { ...cors, "Content-Type": "application/json" } });
  let b: { room?: string; uid?: string; title?: string; body?: string };
  try { b = await req.json(); } catch { return json({ error: "json" }, 400); }
  if (typeof b.room !== "string" || b.room.length < 20 || b.room.length > 64) return json({ error: "room" }, 400);
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data, error } = await sb.from("push_subs").select("endpoint,sub,uid").eq("room", b.room);
  if (error) return json({ error: error.message }, 500);
  const payload = JSON.stringify({
    title: String(b.title ?? "Side Quest").slice(0, 80),
    body: String(b.body ?? "").slice(0, 180),
  });
  let sent = 0;
  for (const s of data ?? []) {
    if (s.uid === b.uid) continue;
    try { await webpush.sendNotification(s.sub, payload, { TTL: 86400, urgency: "high" }); sent++; }
    catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) await sb.from("push_subs").delete().eq("endpoint", s.endpoint);
    }
  }
  return json({ sent });
});
