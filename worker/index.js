const json = (body, status = 200, extraHeaders = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...extraHeaders },
  });

function allowedOrigin(request, env) {
  const origin = request.headers.get("Origin");
  if (!origin) return true; // Native iOS requests do not send Origin.
  const allowed = (env.ALLOWED_ORIGINS || "").split(",").map(v => v.trim()).filter(Boolean);
  return allowed.length === 0 || allowed.includes(origin);
}

function corsHeaders(request, env) {
  const origin = request.headers.get("Origin") || "";
  const allowed = (env.ALLOWED_ORIGINS || "").split(",").map(v => v.trim()).filter(Boolean);
  const headers = {
    "access-control-allow-methods": "POST, GET, OPTIONS",
    "access-control-allow-headers": "authorization, content-type",
    "access-control-max-age": "86400",
    "vary": "Origin",
  };
  if (allowed.length === 0) headers["access-control-allow-origin"] = "*";
  else if (origin && allowed.includes(origin)) headers["access-control-allow-origin"] = origin;
  return headers;
}

export default {
  async fetch(request, env) {
    const cors = corsHeaders(request, env);
    if (!allowedOrigin(request, env)) {
      return json({ error: { message: "Origin is not allowed" } }, 403);
    }
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });

    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "schoolplanner-ai-proxy" }, 200, cors);
    }
    if (request.method !== "POST" || url.pathname !== "/v1/chat/completions") {
      return json({ error: { message: "Not found" } }, 404, cors);
    }

    if (!env.APP_ACCESS_TOKEN || !env.PROVIDER_API_KEY || !env.UPSTREAM_URL || !env.UPSTREAM_MODEL) {
      return json({ error: { message: "AI proxy is not configured. Set Worker secrets and variables." } }, 503, cors);
    }
    const authorization = request.headers.get("Authorization") || "";
    const token = authorization.startsWith("Bearer ") ? authorization.slice(7).trim() : "";
    if (!constantTimeEqual(token, env.APP_ACCESS_TOKEN)) {
      return json({ error: { message: "Invalid application access token" } }, 401, cors);
    }

    const contentLength = Number(request.headers.get("Content-Length") || 0);
    if (contentLength > 7_000_000) return json({ error: { message: "Request is too large (7 MB maximum)" } }, 413, cors);

    let payload;
    try {
      const raw = await request.text();
      if (new TextEncoder().encode(raw).byteLength > 7_000_000) {
        return json({ error: { message: "Request is too large (7 MB maximum)" } }, 413, cors);
      }
      payload = JSON.parse(raw);
    } catch {
      return json({ error: { message: "Request body must be valid JSON" } }, 400, cors);
    }
    if (!Array.isArray(payload.messages) || payload.messages.length < 1 || payload.messages.length > 16) {
      return json({ error: { message: "messages must contain between 1 and 16 entries" } }, 400, cors);
    }
    if (!payload.messages.every(isValidMessage) || !payload.messages.some(message => message.role === "user")) {
      return json({ error: { message: "messages contain an unsupported role or content format" } }, 400, cors);
    }
    const textContextLength = payload.messages.reduce((total, message) => {
      if (typeof message.content === "string") return total + message.content.length;
      return total + message.content.reduce((sum, part) =>
        sum + (part.type === "text" ? part.text.length : 0), 0);
    }, 0);
    if (textContextLength > 180_000) {
      return json({ error: { message: "Conversation context is too long" } }, 413, cors);
    }

    let upstream;
    try {
      upstream = new URL(env.UPSTREAM_URL);
      if (upstream.protocol !== "https:") throw new Error("HTTPS required");
    } catch {
      return json({ error: { message: "UPSTREAM_URL must be a valid HTTPS URL" } }, 500, cors);
    }

    try {
      const response = await fetch(upstream.toString(), {
        method: "POST",
        headers: { "content-type": "application/json", "authorization": `Bearer ${env.PROVIDER_API_KEY}` },
        body: JSON.stringify({
          model: env.UPSTREAM_MODEL,
          messages: payload.messages,
          temperature: typeof payload.temperature === "number" ? Math.min(Math.max(payload.temperature, 0), 1) : 0.2,
          max_tokens: Math.min(Math.max(Number(payload.max_tokens) || 1200, 1), 2000),
          stream: false,
        }),
        signal: AbortSignal.timeout(50_000),
      });
      return new Response(await response.text(), {
        status: response.status,
        headers: { ...cors, "content-type": response.headers.get("content-type") || "application/json", "cache-control": "no-store" },
      });
    } catch {
      return json({ error: { message: "The AI provider could not be reached. Check the provider URL, key, model and account limits." } }, 502, cors);
    }
  },
};

function isValidMessage(message) {
  if (!message || typeof message !== "object" || Array.isArray(message)) return false;
  if (!["system", "user", "assistant"].includes(message.role)) return false;
  if (typeof message.content === "string") {
    return message.content.trim().length > 0 && message.content.length <= 80_000;
  }
  if (!Array.isArray(message.content) || message.content.length < 1 || message.content.length > 4) return false;
  return message.content.every(part => {
    if (!part || typeof part !== "object" || Array.isArray(part)) return false;
    if (part.type === "text") {
      return typeof part.text === "string" && part.text.length <= 80_000;
    }
    if (part.type === "image_url") {
      const imageURL = part.image_url?.url;
      return typeof imageURL === "string" &&
        imageURL.startsWith("data:image/jpeg;base64,") &&
        imageURL.length <= 5_700_000;
    }
    return false;
  });
}

function constantTimeEqual(a, b) {
  if (a.length !== b.length || !a.length) return false;
  let result = 0;
  for (let i = 0; i < a.length; i++) result |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return result === 0;
}
