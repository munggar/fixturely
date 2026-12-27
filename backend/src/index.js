const footballDataCompetitions = new Set([
  'PL',
  'PD',
  'SA',
  'BL1',
  'FL1',
]);
const sportmonksLeagues = '8,564,384,82,301';
const footballDataCrestPath = /^\/v1\/crests\/football-data\/(\d{1,8})\.png$/;

function validTeamLogoUrl(value) {
  if (typeof value !== 'string') return null;
  let url;
  try {
    url = new URL(value);
  } catch {
    return null;
  }
  if (url.protocol !== 'https:' || url.username || url.password || url.port) {
    return null;
  }
  const valid =
    (url.hostname === 'crests.football-data.org' &&
      /^\/\d{1,8}\.png$/.test(url.pathname)) ||
    (url.hostname === 'media.api-sports.io' &&
      /^\/football\/teams\/\d+\.(png|jpe?g|webp)$/i.test(url.pathname)) ||
    (url.hostname === 'cdn.sportmonks.com' &&
      /^\/images\/soccer\/teams\/.+\.(png|jpe?g|webp)$/i.test(url.pathname)) ||
    (url.hostname === 'www.thesportsdb.com' &&
      /^\/images\/media\/team\/badge\/[a-z\d_-]+\.png(?:\/(?:small|medium|large))?$/i.test(url.pathname));
  return valid ? url : null;
}

class ProxyError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function validDate(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value ?? '')) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) &&
    date.toISOString().slice(0, 10) === value;
}

function requiredDate(url, name) {
  const value = url.searchParams.get(name);
  if (!validDate(value)) {
    throw new ProxyError(400, `Invalid or missing ${name} date.`);
  }
  return value;
}

function dateRange(url, fromName, toName) {
  const from = requiredDate(url, fromName);
  const to = requiredDate(url, toName);
  const days = (Date.parse(`${to}T00:00:00Z`) -
    Date.parse(`${from}T00:00:00Z`)) / 86400000;
  if (days < 0 || days > 14) {
    throw new ProxyError(400, 'Date range must be between 0 and 14 days.');
  }
  return { from, to };
}

function requiredSecret(env, name, provider) {
  const value = env[name];
  if (typeof value !== 'string' || value.trim() === '') {
    throw new ProxyError(503, `${provider} key is not configured on the Worker.`);
  }
  return value;
}

function upstreamFor(url, env) {
  const { pathname, searchParams } = url;
  const crestMatch = pathname.match(footballDataCrestPath);
  if (crestMatch) {
    return {
      provider: 'Football-Data crest',
      url: `https://crests.football-data.org/${crestMatch[1]}.png`,
      headers: {},
      publicAsset: true,
    };
  }

  if (pathname === '/v1/team-logo') {
    const logoUrl = validTeamLogoUrl(searchParams.get('url'));
    if (logoUrl === null) {
      throw new ProxyError(400, 'Invalid team logo URL.');
    }
    return {
      provider: 'Team logo',
      url: logoUrl.toString(),
      headers: {},
      publicAsset: true,
    };
  }

  if (pathname === '/v1/api-football/fixtures') {
    const apiKey = requiredSecret(
      env,
      'API_FOOTBALL_API_KEY',
      'API-Football',
    );
    const id = searchParams.get('id');
    const parameters = new URLSearchParams();
    if (id !== null) {
      if (!/^\d+$/.test(id) || Number(id) < 1) {
        throw new ProxyError(400, 'Invalid fixture id.');
      }
      parameters.set('id', id);
    } else {
      parameters.set('date', requiredDate(url, 'date'));
      parameters.set('timezone', 'Asia/Jakarta');
    }
    return {
      provider: 'API-Football',
      url: `https://v3.football.api-sports.io/fixtures?${parameters}`,
      headers: { 'x-apisports-key': apiKey },
    };
  }

  if (pathname === '/v1/football-data/matches') {
    const apiKey = requiredSecret(
      env,
      'FOOTBALL_DATA_API_KEY',
      'Football-Data.org',
    );
    const requested = (searchParams.get('competitions') ?? '')
      .split(',')
      .filter(Boolean);
    if (
      requested.length === 0 ||
      requested.some((code) => !footballDataCompetitions.has(code))
    ) {
      throw new ProxyError(400, 'Invalid competition filter.');
    }
    const { from, to } = dateRange(url, 'dateFrom', 'dateTo');
    const parameters = new URLSearchParams({
      competitions: [...new Set(requested)].join(','),
      dateFrom: from,
      dateTo: to,
    });
    return {
      provider: 'Football-Data.org',
      url: `https://api.football-data.org/v4/matches?${parameters}`,
      headers: { 'X-Auth-Token': apiKey },
    };
  }

  if (pathname === '/v1/sportmonks/fixtures') {
    const apiKey = requiredSecret(env, 'SPORTMONKS_API_KEY', 'Sportmonks');
    const { from, to } = dateRange(url, 'from', 'to');
    const pageText = searchParams.get('page') ?? '1';
    if (!/^(?:[1-9]|1\d|20)$/.test(pageText)) {
      throw new ProxyError(400, 'Page must be between 1 and 20.');
    }
    const parameters = new URLSearchParams({
      api_token: apiKey,
      include: 'participants;scores;state',
      filters: `fixtureLeagues:${sportmonksLeagues}`,
      per_page: '50',
      page: pageText,
    });
    return {
      provider: 'Sportmonks',
      url: `https://api.sportmonks.com/v3/football/fixtures/between/${from}/${to}?${parameters}`,
      headers: {},
    };
  }

  if (pathname === '/v1/sportsdb/events') {
    const date = requiredDate(url, 'date');
    return {
      provider: 'TheSportsDB',
      url: `https://www.thesportsdb.com/api/v1/json/123/eventsday.php?d=${date}&s=Soccer`,
      headers: {},
    };
  }

  throw new ProxyError(404, 'Unknown API endpoint.');
}

function corsHeaders(request, env) {
  const origin = request.headers.get('Origin');
  const allowedOrigins = (env.ALLOWED_ORIGINS ?? '*')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean);
  const wildcard = allowedOrigins.includes('*');
  let localDevelopmentOrigin = false;
  if (origin && allowedOrigins.length === 0) {
    try {
      const parsedOrigin = new URL(origin);
      localDevelopmentOrigin =
        parsedOrigin.protocol === 'http:' &&
        ['localhost', '127.0.0.1', '[::1]'].includes(parsedOrigin.hostname);
    } catch {
      localDevelopmentOrigin = false;
    }
  }
  const originAllowed =
    !origin ||
    wildcard ||
    allowedOrigins.includes(origin) ||
    localDevelopmentOrigin;
  return {
    originAllowed,
    headers: {
      ...(originAllowed && (wildcard || origin)
        ? { 'Access-Control-Allow-Origin': wildcard ? '*' : origin }
        : {}),
      'Access-Control-Allow-Methods': 'GET, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
      'Access-Control-Max-Age': '86400',
      Vary: 'Origin',
      'Cache-Control': 'no-store',
    },
  };
}

function jsonResponse(status, body, headers) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...headers,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}

export default {
  async fetch(request, env) {
    const cors = corsHeaders(request, env);
    if (!cors.originAllowed) {
      return jsonResponse(403, { error: 'Origin is not allowed.' }, cors.headers);
    }
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: cors.headers });
    }
    if (request.method !== 'GET') {
      return jsonResponse(405, { error: 'Only GET is supported.' }, cors.headers);
    }

    const requestUrl = new URL(request.url);
    if (requestUrl.pathname === '/health') {
      return jsonResponse(200, { status: 'ok' }, cors.headers);
    }

    let upstream;
    try {
      upstream = upstreamFor(requestUrl, env);
    } catch (error) {
      if (error instanceof ProxyError) {
        return jsonResponse(error.status, { error: error.message }, cors.headers);
      }
      throw error;
    }

    if (!upstream.publicAsset) {
      if (!env.LIMITER) {
        return jsonResponse(
          503,
          { error: 'Worker rate limiter is not configured.' },
          cors.headers,
        );
      }
      const limit = await env.LIMITER.limit({
        key: request.headers.get('CF-Connecting-IP') ?? 'unknown',
      });
      if (!limit.success) {
        return jsonResponse(429, { error: 'Too many requests.' }, cors.headers);
      }
    }

    try {
      const response = await fetch(upstream.url, {
        method: 'GET',
        headers: upstream.headers,
      });
      if (!response.ok) {
        return jsonResponse(
          502,
          { error: `${upstream.provider} returned HTTP ${response.status}.` },
          cors.headers,
        );
      }
      if (upstream.publicAsset) {
        const contentType = response.headers.get('Content-Type') ?? '';
        if (!contentType.startsWith('image/')) {
          return jsonResponse(
            502,
            { error: `${upstream.provider} returned an invalid image.` },
            cors.headers,
          );
        }
        return new Response(await response.arrayBuffer(), {
          status: 200,
          headers: {
            ...cors.headers,
            'Content-Type': contentType,
            'Cache-Control': 'public, max-age=604800, immutable',
          },
        });
      }
      return new Response(await response.text(), {
        status: 200,
        headers: {
          ...cors.headers,
          'Content-Type':
            response.headers.get('Content-Type') ?? 'application/json',
        },
      });
    } catch {
      return jsonResponse(
        502,
        { error: `${upstream.provider} is temporarily unavailable.` },
        cors.headers,
      );
    }
  },
};
