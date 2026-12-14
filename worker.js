// Cloudflare Worker هم‌دان. فعلاً فقط بررسی سلامت؛ توکن کلاس زنده در مرحله بعد اضافه می‌شود.
const cors = origin => ({
  "Access-Control-Allow-Origin": origin,
  "Access-Control-Allow-Headers": "authorization, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
});

export default {
  async fetch(req, env) {
    const origin = env.ALLOWED_ORIGIN || "*";
    const url = new URL(req.url);
    if (req.method === "OPTIONS") return new Response(null, { headers: cors(origin) });
    if (url.pathname === "/api/health")
      return Response.json({ ok: true, app: "hamdan" }, { headers: cors(origin) });
    return Response.json({ error: "not_found" }, { status: 404, headers: cors(origin) });
  },
};
