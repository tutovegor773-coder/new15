import test from "node:test";
import assert from "node:assert/strict";
import worker from "./index.js";

const env = {
  APP_ACCESS_TOKEN: "test-app-token",
  PROVIDER_API_KEY: "test-provider-secret",
  UPSTREAM_URL: "https://provider.example/v1/chat/completions",
  UPSTREAM_MODEL: "test-model",
};

function request(path, { method = "GET", token, body } = {}) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  if (body !== undefined) headers["content-type"] = "application/json";
  return new Request(`https://proxy.example${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

test("health endpoint is public and does not expose configuration", async () => {
  const response = await worker.fetch(request("/health"), env);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { ok: true, service: "schoolplanner-ai-proxy" });
});

test("rejects requests without the app access token", async () => {
  const response = await worker.fetch(request("/v1/chat/completions", {
    method: "POST",
    body: { messages: [{ role: "user", content: "test" }] },
  }), env);
  assert.equal(response.status, 401);
});

test("proxies authorized requests using the server-side provider secret", async () => {
  const originalFetch = globalThis.fetch;
  let upstreamRequest;
  globalThis.fetch = async (url, options) => {
    upstreamRequest = { url: String(url), options };
    return new Response(JSON.stringify({
      choices: [{ message: { role: "assistant", content: "Проверка пройдена" } }],
    }), { status: 200, headers: { "content-type": "application/json" } });
  };

  try {
    const response = await worker.fetch(request("/v1/chat/completions", {
      method: "POST",
      token: env.APP_ACCESS_TOKEN,
      body: {
        model: "model-from-client-is-not-trusted",
        messages: [{ role: "user", content: "Объясни закон Ома" }],
        temperature: 0.2,
        max_tokens: 1600,
      },
    }), env);

    assert.equal(response.status, 200);
    const result = await response.json();
    assert.equal(result.choices[0].message.content, "Проверка пройдена");
    assert.equal(upstreamRequest.url, env.UPSTREAM_URL);
    assert.equal(upstreamRequest.options.headers.authorization, `Bearer ${env.PROVIDER_API_KEY}`);
    assert.equal(JSON.parse(upstreamRequest.options.body).model, env.UPSTREAM_MODEL);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("rejects malformed or empty message lists", async () => {
  const response = await worker.fetch(request("/v1/chat/completions", {
    method: "POST",
    token: env.APP_ACCESS_TOKEN,
    body: { messages: [] },
  }), env);
  assert.equal(response.status, 400);
});

test("requires HTTPS for the upstream provider", async () => {
  const response = await worker.fetch(request("/v1/chat/completions", {
    method: "POST",
    token: env.APP_ACCESS_TOKEN,
    body: { messages: [{ role: "user", content: "test" }] },
  }), { ...env, UPSTREAM_URL: "http://provider.example/chat" });
  assert.equal(response.status, 500);
});

test("rejects a browser origin outside the configured allowlist", async () => {
  const response = await worker.fetch(new Request("https://proxy.example/v1/chat/completions", {
    method: "POST",
    headers: {
      authorization: `Bearer ${env.APP_ACCESS_TOKEN}`,
      "content-type": "application/json",
      origin: "https://untrusted.example",
    },
    body: JSON.stringify({ messages: [{ role: "user", content: "test" }] }),
  }), { ...env, ALLOWED_ORIGINS: "https://schoolplanner.example" });
  assert.equal(response.status, 403);
  assert.equal(response.headers.get("access-control-allow-origin"), null);
});

test("rejects unsupported message roles and content shapes", async () => {
  const response = await worker.fetch(request("/v1/chat/completions", {
    method: "POST",
    token: env.APP_ACCESS_TOKEN,
    body: { messages: [{ role: "tool", content: "unexpected" }] },
  }), env);
  assert.equal(response.status, 400);
});

test("accepts a bounded image payload without counting base64 as text context", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => new Response(JSON.stringify({
    choices: [{ message: { role: "assistant", content: "Изображение принято" } }],
  }), { status: 200, headers: { "content-type": "application/json" } });

  try {
    const response = await worker.fetch(request("/v1/chat/completions", {
      method: "POST",
      token: env.APP_ACCESS_TOKEN,
      body: {
        messages: [{
          role: "user",
          content: [
            { type: "text", text: "Объясни задание на изображении." },
            { type: "image_url", image_url: { url: "data:image/jpeg;base64," + "A".repeat(240_000) } },
          ],
        }],
      },
    }), env);
    assert.equal(response.status, 200);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
