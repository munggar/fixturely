import assert from 'node:assert/strict';
import { test } from 'node:test';

import worker from '../src/index.js';

const limiter = { limit: async () => ({ success: true }) };
const originalFetch = globalThis.fetch;

test('rejects an invalid date without calling an upstream API', async () => {
  globalThis.fetch = async () => {
    assert.fail('Upstream should not be called for invalid input.');
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/api-football/fixtures?date=2026-02-30'),
      { API_FOOTBALL_API_KEY: 'test-secret', LIMITER: limiter },
    );
    assert.equal(response.status, 400);
    assert.match((await response.json()).error, /date/i);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('does not proxy a provider request if its Worker secret is missing', async () => {
  globalThis.fetch = async () => {
    assert.fail('Upstream should not be called without a configured secret.');
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/api-football/fixtures?date=2026-12-26'),
      { LIMITER: limiter },
    );
    assert.equal(response.status, 503);
    assert.match((await response.json()).error, /not configured/i);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('forwards the API key only to the provider and returns fixture data', async () => {
  const testSecret = 'worker-test-secret';
  globalThis.fetch = async (url, options) => {
    assert.match(url, /^https:\/\/v3\.football\.api-sports\.io\/fixtures\?/);
    assert.equal(options.headers['x-apisports-key'], testSecret);
    return new Response('{"response":[]}', {
      headers: { 'Content-Type': 'application/json' },
    });
  };
  try {
    const response = await worker.fetch(
      new Request(
        'https://fixturely.example/v1/api-football/fixtures?date=2026-12-26',
        { headers: { Origin: 'https://app.example' } },
      ),
      {
        API_FOOTBALL_API_KEY: testSecret,
        ALLOWED_ORIGINS: 'https://app.example',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    assert.equal(
      response.headers.get('Access-Control-Allow-Origin'),
      'https://app.example',
    );
    assert.deepEqual(await response.json(), { response: [] });
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('serves Football-Data crests through a CORS-enabled public image route', async () => {
  const bytes = new Uint8Array([137, 80, 78, 71]);
  globalThis.fetch = async (url) => {
    assert.equal(url, 'https://crests.football-data.org/58.png');
    return new Response(bytes, {
      headers: { 'Content-Type': 'image/png' },
    });
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/crests/football-data/58.png', {
        headers: { Origin: 'https://app.example' },
      }),
      {
        ALLOWED_ORIGINS: 'https://app.example',
        LIMITER: {
          limit: async () => {
            assert.fail('Public crest images should not consume API rate limits.');
          },
        },
      },
    );
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('Access-Control-Allow-Origin'), 'https://app.example');
    assert.equal(response.headers.get('Content-Type'), 'image/png');
    assert.match(response.headers.get('Cache-Control'), /max-age=604800/);
    assert.deepEqual([...new Uint8Array(await response.arrayBuffer())], [...bytes]);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('restricts Football-Data queries to supported competitions', async () => {
  globalThis.fetch = async (url, options) => {
    const upstreamUrl = new URL(url);
    assert.equal(
      upstreamUrl.searchParams.get('competitions'),
      'PL,PD,SA,BL1,FL1',
    );
    assert.equal(upstreamUrl.searchParams.get('dateFrom'), '2026-12-25');
    assert.equal(options.headers['X-Auth-Token'], 'football-data-test-secret');
    return new Response('{"matches":[]}', {
      headers: { 'Content-Type': 'application/json' },
    });
  };
  try {
    const response = await worker.fetch(
      new Request(
        'https://fixturely.example/v1/football-data/matches?competitions=PL,PD,SA,BL1,FL1&dateFrom=2026-12-25&dateTo=2026-12-27',
      ),
      {
        FOOTBALL_DATA_API_KEY: 'football-data-test-secret',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { matches: [] });
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('allows Sportmonks pagination beyond the first four pages', async () => {
  globalThis.fetch = async (url) => {
    assert.match(url, /page=5/);
    return new Response('{"data":[],"pagination":{"has_more":false}}', {
      headers: { 'Content-Type': 'application/json' },
    });
  };
  try {
    const response = await worker.fetch(
      new Request(
        'https://fixturely.example/v1/sportmonks/fixtures?from=2026-12-26&to=2026-12-27&page=5',
      ),
      { SPORTMONKS_API_KEY: 'sportmonks-test-secret', LIMITER: limiter },
    );
    assert.equal(response.status, 200);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('enforces the per-client rate limit before calling providers', async () => {
  globalThis.fetch = async () => {
    assert.fail('Upstream should not be called after the rate limit is reached.');
  };
  try {
    const response = await worker.fetch(
      new Request(
        'https://fixturely.example/v1/api-football/fixtures?date=2026-12-26',
        { headers: { 'CF-Connecting-IP': '192.0.2.1' } },
      ),
      {
        API_FOOTBALL_API_KEY: 'test-secret',
        LIMITER: { limit: async ({ key }) => {
          assert.equal(key, '192.0.2.1');
          return { success: false };
        } },
      },
    );
    assert.equal(response.status, 429);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('blocks requests from origins outside the configured allowlist', async () => {
  const response = await worker.fetch(
    new Request('https://fixturely.example/health', {
      headers: { Origin: 'https://untrusted.example' },
    }),
    { ALLOWED_ORIGINS: 'https://app.example', LIMITER: limiter },
  );
  assert.equal(response.status, 403);
});

test('allows localhost development origins when no production origin is set', async () => {
  const response = await worker.fetch(
    new Request('https://fixturely.example/health', {
      headers: { Origin: 'http://localhost:5173' },
    }),
    { ALLOWED_ORIGINS: '', LIMITER: limiter },
  );
  assert.equal(response.status, 200);
  assert.equal(
    response.headers.get('Access-Control-Allow-Origin'),
    'http://localhost:5173',
  );
});

test('still blocks non-local browser origins when the allowlist is empty', async () => {
  const response = await worker.fetch(
    new Request('https://fixturely.example/health', {
      headers: { Origin: 'https://untrusted.example' },
    }),
    { ALLOWED_ORIGINS: '', LIMITER: limiter },
  );
  assert.equal(response.status, 403);
});
