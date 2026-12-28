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

test('proxies ESPN full-calendar queries with a high result limit', async () => {
  globalThis.fetch = async (url) => {
    const upstream = new URL(url);
    assert.equal(upstream.hostname, 'site.api.espn.com');
    assert.equal(upstream.searchParams.get('dates'), '2026');
    assert.equal(upstream.searchParams.get('limit'), '500');
    return new Response('{"events":[]}');
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/espn/scoreboard?league=eng.1&year=2026'),
      { LIMITER: limiter },
    );
    assert.equal(response.status, 200);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('proxies TheSportsDB complete league-season schedules', async () => {
  globalThis.fetch = async (url) => {
    const upstream = new URL(url);
    assert.equal(upstream.hostname, 'www.thesportsdb.com');
    assert.equal(upstream.pathname, '/api/v1/json/123/eventsseason.php');
    assert.equal(upstream.searchParams.get('id'), '4328');
    assert.equal(upstream.searchParams.get('s'), '2026-2027');
    return new Response('{"events":[]}');
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/sportsdb/events-season?league=PL&season=2026-2027'),
      { LIMITER: limiter },
    );
    assert.equal(response.status, 200);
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

test('aggregates providers, deduplicates fixtures, and preserves the primary score/status', async () => {
  const date = '2027-07-20';
  const calls = [];
  globalThis.fetch = async (url) => {
    const upstream = new URL(url);
    calls.push(upstream);
    if (upstream.hostname === 'v3.football.api-sports.io') {
      const league = upstream.searchParams.get('league');
      return new Response(JSON.stringify({
        paging: { current: 1, total: 1 },
        response: league === '39' ? [{
          fixture: { id: 901, date: `${date}T18:00:00Z`, status: { short: '1H' } },
          league: { id: 39 },
          teams: {
            home: { name: 'Arsenal', logo: 'https://media.api-sports.io/football/teams/42.png' },
            away: { name: 'Chelsea', logo: 'https://media.api-sports.io/football/teams/49.png' },
          },
          goals: { home: 1, away: 0 },
        }] : [],
      }));
    }
    if (upstream.hostname === 'api.football-data.org') {
      return new Response(JSON.stringify({
        resultSet: { count: 1 },
        matches: [{
          utcDate: `${date}T18:00:00Z`,
          status: 'FINISHED',
          competition: { code: 'PL' },
          homeTeam: { name: 'Arsenal FC', crest: 'https://crests.football-data.org/42.png' },
          awayTeam: { name: 'Chelsea FC', crest: 'https://crests.football-data.org/49.png' },
          score: { fullTime: { home: 4, away: 3 } },
        }],
      }));
    }
    if (upstream.hostname === 'api.sportmonks.com') {
      return new Response(JSON.stringify({
        data: [{
          league_id: 8,
          starting_at_timestamp: Date.parse(`${date}T18:00:00Z`) / 1000,
          participants: [
            { name: 'Arsenal', meta: { location: 'home' } },
            { name: 'Chelsea', meta: { location: 'away' } },
          ],
          scores: [],
          state: { developer_name: 'FT' },
        }],
        pagination: { has_more: false },
      }));
    }
    if (upstream.hostname === 'www.thesportsdb.com') {
      return new Response(JSON.stringify({ events: [{
        idLeague: '4328',
        strTimestamp: `${date}T18:00:00Z`,
        strHomeTeam: 'Arsenal',
        strAwayTeam: 'Chelsea',
        strStatus: 'Finished',
      }] }));
    }
    if (upstream.hostname === 'site.api.espn.com') {
      return new Response(JSON.stringify({ events: [] }));
    }
    assert.fail(`Unexpected upstream ${upstream.hostname}`);
  };
  try {
    const response = await worker.fetch(
      new Request(`https://fixturely.example/v1/matches?from=${date}&to=${date}`),
      {
        API_FOOTBALL_API_KEY: 'api-football-secret',
        FOOTBALL_DATA_API_KEY: 'football-data-secret',
        SPORTMONKS_API_KEY: 'sportmonks-secret',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    const payload = await response.json();
    assert.equal(payload.games.length, 1);
    assert.equal(payload.games[0].home, 'Arsenal');
    assert.equal(payload.games[0].away, 'Chelsea');
    assert.equal(payload.games[0].status, 'live');
    assert.equal(payload.games[0].hg, 1);
    assert.equal(payload.games[0].ag, 0);
    assert.equal(payload.games[0].afId, 901);
    assert.ok(payload.games[0].homeLogo);
    assert.equal(payload.games[0].sources.length, 4);
    assert.ok(payload.availableSources.includes('API-Football'));
    assert.equal(payload.cacheState, 'miss');
    assert.equal(calls.filter((url) => url.hostname === 'v3.football.api-sports.io').length, 5);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('aggregated match endpoint paginates API-Football fixtures', async () => {
  const date = '2027-08-02';
  const requestedPages = [];
  globalThis.fetch = async (url) => {
    const upstream = new URL(url);
    if (upstream.hostname === 'v3.football.api-sports.io') {
      if (upstream.searchParams.get('league') === '39') {
        requestedPages.push(Number(upstream.searchParams.get('page')));
        return new Response(JSON.stringify({
          paging: { current: Number(upstream.searchParams.get('page')), total: 2 },
          response: [],
        }));
      }
      return new Response('{"paging":{"current":1,"total":1},"response":[]}');
    }
    if (upstream.hostname === 'api.football-data.org') return new Response('{"matches":[]}');
    if (upstream.hostname === 'api.sportmonks.com') return new Response('{"data":[],"pagination":{"has_more":false}}');
    if (upstream.hostname === 'www.thesportsdb.com') return new Response('{"events":[]}');
    if (upstream.hostname === 'site.api.espn.com') return new Response('{"events":[]}');
    assert.fail(`Unexpected upstream ${upstream.hostname}`);
  };
  try {
    const response = await worker.fetch(
      new Request(`https://fixturely.example/v1/matches?from=${date}&to=${date}`),
      {
        API_FOOTBALL_API_KEY: 'api-football-secret',
        FOOTBALL_DATA_API_KEY: 'football-data-secret',
        SPORTMONKS_API_KEY: 'sportmonks-secret',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    assert.deepEqual(requestedPages, [1, 2]);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('wide match ranges include old and recent schedules from open sources', async () => {
  const from = '2027-07-01';
  const to = '2027-09-01';
  globalThis.fetch = async (url) => {
    const upstream = new URL(url);
    if (upstream.hostname === 'v3.football.api-sports.io') {
      return new Response('{"paging":{"current":1,"total":1},"response":[]}');
    }
    if (upstream.hostname === 'api.football-data.org') return new Response('{"matches":[]}');
    if (upstream.hostname === 'api.sportmonks.com') {
      return new Response('{"data":[],"pagination":{"has_more":false}}');
    }
    if (upstream.hostname === 'www.thesportsdb.com') {
      const events = upstream.searchParams.get('id') === '4328' ? [{
        idLeague: '4328',
        strTimestamp: '2027-08-10T12:00:00Z',
        strHomeTeam: 'Arsenal',
        strAwayTeam: 'Chelsea',
        strStatus: 'Finished',
        intHomeScore: '2',
        intAwayScore: '1',
      }] : [];
      return new Response(JSON.stringify({ events }));
    }
    if (upstream.hostname === 'site.api.espn.com') {
      const events = upstream.pathname.endsWith('/eng.1/scoreboard') ? [{
        date: '2027-08-20T12:00:00Z',
        competitions: [{
          date: '2027-08-20T12:00:00Z',
          status: { type: { state: 'post', completed: true } },
          competitors: [
            { homeAway: 'home', score: '3', team: { displayName: 'Liverpool' } },
            { homeAway: 'away', score: '0', team: { displayName: 'Everton' } },
          ],
        }],
      }] : [];
      return new Response(JSON.stringify({ events }));
    }
    assert.fail(`Unexpected upstream ${upstream.hostname}`);
  };
  try {
    const response = await worker.fetch(
      new Request(`https://fixturely.example/v1/matches?from=${from}&to=${to}`),
      {
        API_FOOTBALL_API_KEY: 'api-football-secret',
        FOOTBALL_DATA_API_KEY: 'football-data-secret',
        SPORTMONKS_API_KEY: 'sportmonks-secret',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    const payload = await response.json();
    assert.deepEqual(payload.games.map((game) => game.home), ['Liverpool', 'Arsenal']);
    assert.ok(payload.availableSources.includes('TheSportsDB'));
    assert.ok(payload.availableSources.includes('ESPN'));
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('match cache serves repeated queries without repeating provider requests', async () => {
  const date = '2027-09-11';
  let calls = 0;
  globalThis.fetch = async (url) => {
    calls++;
    const host = new URL(url).hostname;
    if (host === 'v3.football.api-sports.io') return new Response('{"paging":{"current":1,"total":1},"response":[]}');
    if (host === 'api.football-data.org') return new Response('{"matches":[]}');
    if (host === 'api.sportmonks.com') return new Response('{"data":[],"pagination":{"has_more":false}}');
    if (host === 'www.thesportsdb.com') return new Response('{"events":[]}');
    if (host === 'site.api.espn.com') return new Response('{"events":[]}');
    assert.fail(`Unexpected upstream ${host}`);
  };
  try {
    const request = new Request(`https://fixturely.example/v1/matches?from=${date}&to=${date}`);
    const env = {
      API_FOOTBALL_API_KEY: 'api-football-secret',
      FOOTBALL_DATA_API_KEY: 'football-data-secret',
      SPORTMONKS_API_KEY: 'sportmonks-secret',
      LIMITER: limiter,
    };
    const first = await worker.fetch(request, env);
    assert.equal((await first.json()).cacheState, 'miss');
    const callsAfterFirst = calls;
    const second = await worker.fetch(request, env);
    assert.equal((await second.json()).cacheState, 'fresh');
    assert.equal(calls, callsAfterFirst);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('match stream emits a cached snapshot as a server-sent event', async () => {
  globalThis.fetch = async () => {
    assert.fail('A fresh cached snapshot must not call providers.');
  };
  try {
    const response = await worker.fetch(
      new Request('https://fixturely.example/v1/matches/stream?from=2027-09-11&to=2027-09-11'),
      {
        API_FOOTBALL_API_KEY: 'api-football-secret',
        FOOTBALL_DATA_API_KEY: 'football-data-secret',
        SPORTMONKS_API_KEY: 'sportmonks-secret',
        LIMITER: limiter,
      },
    );
    assert.equal(response.status, 200);
    assert.match(response.headers.get('Content-Type'), /text\/event-stream/);
    const reader = response.body.getReader();
    const first = await reader.read();
    const event = new TextDecoder().decode(first.value);
    assert.match(event, /^event: matches\ndata: /);
    assert.match(event, /"cacheState":"fresh"/);
    await reader.cancel();
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('aggregator cools down a provider after 429 and preserves other provider data', async () => {
  const firstDate = '2028-11-09';
  const nextDate = '2028-11-10';
  let apiFootballCalls = 0;
  globalThis.fetch = async (url) => {
    const host = new URL(url).hostname;
    if (host === 'v3.football.api-sports.io') {
      apiFootballCalls++;
      return new Response('{"message":"rate limited"}', {
        status: 429,
        headers: { 'Retry-After': '120' },
      });
    }
    if (host === 'api.football-data.org') return new Response('{"matches":[]}');
    if (host === 'api.sportmonks.com') {
      return new Response('{"data":[],"pagination":{"has_more":false}}');
    }
    if (host === 'www.thesportsdb.com') return new Response('{"events":[]}');
    if (host === 'site.api.espn.com') return new Response('{"events":[]}');
    assert.fail(`Unexpected upstream ${host}`);
  };
  try {
    const env = {
      API_FOOTBALL_API_KEY: 'api-football-secret',
      FOOTBALL_DATA_API_KEY: 'football-data-secret',
      SPORTMONKS_API_KEY: 'sportmonks-secret',
      LIMITER: limiter,
    };
    const first = await worker.fetch(
      new Request(`https://fixturely.example/v1/matches?from=${firstDate}&to=${firstDate}`),
      env,
    );
    assert.equal(first.status, 200);
    const firstPayload = await first.json();
    assert.ok(firstPayload.errors.some((error) => error.includes('API-Football')));
    assert.ok(!firstPayload.availableSources.includes('API-Football'));
    assert.ok(firstPayload.availableSources.includes('Football-Data.org'));
    const callsAtCooldown = apiFootballCalls;

    const second = await worker.fetch(
      new Request(`https://fixturely.example/v1/matches?from=${nextDate}&to=${nextDate}`),
      env,
    );
    assert.equal(second.status, 200);
    const secondPayload = await second.json();
    assert.ok(secondPayload.errors.some((error) => error.includes('API-Football')));
    assert.equal(apiFootballCalls, callsAtCooldown);
    assert.ok(secondPayload.availableSources.includes('Sportmonks'));

    const direct = await worker.fetch(
      new Request('https://fixturely.example/v1/api-football/fixtures?date=2028-11-11'),
      env,
    );
    assert.equal(direct.status, 429);
    assert.equal(apiFootballCalls, callsAtCooldown);
    assert.ok(Number(direct.headers.get('Retry-After')) > 0);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
