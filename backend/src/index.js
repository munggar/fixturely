const footballDataCompetitions = new Set([
  'PL',
  'PD',
  'SA',
  'BL1',
  'FL1',
]);
const sportmonksLeagues = '8,564,384,82,301';
const apiFootballLeagues = {
  PL: '39',
  PD: '140',
  SA: '135',
  BL1: '78',
  FL1: '61',
};
const sportsDbLeagues = {
  PL: '4328',
  PD: '4335',
  SA: '4332',
  BL1: '4331',
  FL1: '4334',
};
const espnLeagues = {
  PL: 'eng.1',
  PD: 'esp.1',
  SA: 'ita.1',
  BL1: 'ger.1',
  FL1: 'fra.1',
};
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
  constructor(status, message, retryAfterSeconds = null) {
    super(message);
    this.status = status;
    this.retryAfterSeconds = retryAfterSeconds;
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

function dateRange(url, fromName, toName, maximumDays = 31) {
  const from = requiredDate(url, fromName);
  const to = requiredDate(url, toName);
  const days = (Date.parse(`${to}T00:00:00Z`) -
    Date.parse(`${from}T00:00:00Z`)) / 86400000;
  if (days < 0 || days >= maximumDays) {
    throw new ProxyError(
      400,
      `Date range must be between 0 and ${maximumDays - 1} days.`,
    );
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
    } else if (searchParams.has('from') || searchParams.has('to')) {
      const { from, to } = dateRange(url, 'from', 'to', 366);
      parameters.set('from', from);
      parameters.set('to', to);
      parameters.set('timezone', 'Asia/Jakarta');
      const league = searchParams.get('league');
      if (league !== null) {
        if (!Object.values(apiFootballLeagues).includes(league)) {
          throw new ProxyError(400, 'Invalid competition filter.');
        }
        parameters.set('league', league);
      }
      const page = searchParams.get('page') ?? '1';
      if (!/^(?:[1-9]|[1-9]\d|100)$/.test(page)) {
        throw new ProxyError(400, 'Page must be between 1 and 100.');
      }
      parameters.set('page', page);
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
    const { from, to } = dateRange(url, 'dateFrom', 'dateTo', 366);
    const limit = searchParams.get('limit') ?? '500';
    const offset = searchParams.get('offset') ?? '0';
    if (!/^(?:[1-9]\d?|[1-4]\d\d|500)$/.test(limit) ||
        !/^\d{1,7}$/.test(offset)) {
      throw new ProxyError(400, 'Invalid pagination parameters.');
    }
    const parameters = new URLSearchParams({
      competitions: [...new Set(requested)].join(','),
      dateFrom: from,
      dateTo: to,
      limit,
      offset,
    });
    return {
      provider: 'Football-Data.org',
      url: `https://api.football-data.org/v4/matches?${parameters}`,
      headers: { 'X-Auth-Token': apiKey },
    };
  }

  if (pathname === '/v1/sportmonks/fixtures') {
    const apiKey = requiredSecret(env, 'SPORTMONKS_API_KEY', 'Sportmonks');
    const { from, to } = dateRange(url, 'from', 'to', 366);
    const pageText = searchParams.get('page') ?? '1';
    if (!/^(?:[1-9]|[1-9]\d|100)$/.test(pageText)) {
      throw new ProxyError(400, 'Page must be between 1 and 100.');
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

  if (pathname === '/v1/sportsdb/events-season') {
    const league = searchParams.get('league');
    const season = searchParams.get('season');
    const startYear = Number(season?.slice(0, 4));
    const endYear = Number(season?.slice(5, 9));
    if (!sportsDbLeagues[league] ||
        !/^\d{4}-\d{4}$/.test(season ?? '') ||
        endYear !== startYear + 1) {
      throw new ProxyError(400, 'Invalid league season.');
    }
    return {
      provider: 'TheSportsDB',
      url: `https://www.thesportsdb.com/api/v1/json/123/eventsseason.php?id=${sportsDbLeagues[league]}&s=${season}`,
      headers: {},
    };
  }

  if (pathname === '/v1/espn/scoreboard') {
    const league = searchParams.get('league');
    if (!Object.values(espnLeagues).includes(league)) {
      throw new ProxyError(400, 'Invalid competition filter.');
    }
    const year = searchParams.get('year');
    const date = searchParams.has('date') ? requiredDate(url, 'date') : null;
    if (year !== null && !/^\d{4}$/.test(year)) {
      throw new ProxyError(400, 'Invalid ESPN calendar year.');
    }
    if (year === null && date === null) {
      throw new ProxyError(400, 'Missing ESPN calendar date.');
    }
    const compactDate = year ?? date.replaceAll('-', '');
    return {
      provider: 'ESPN',
      url: `https://site.api.espn.com/apis/site/v2/sports/soccer/${league}/scoreboard?dates=${compactDate}&limit=500`,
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

function providerRoute(pathname, parameters) {
  const url = new URL(`https://fixturely-internal${pathname}`);
  for (const [key, value] of Object.entries(parameters)) {
    url.searchParams.set(key, `${value}`);
  }
  return url;
}

const _providerCooldowns = new Map();

function retryAfterMilliseconds(value, fallbackMilliseconds = 60000) {
  const seconds = Number(value);
  if (Number.isFinite(seconds) && seconds > 0) {
    return Math.min(seconds * 1000, 60 * 60 * 1000);
  }
  const timestamp = Date.parse(value ?? '');
  if (Number.isFinite(timestamp)) {
    return Math.max(1000, Math.min(timestamp - Date.now(), 60 * 60 * 1000));
  }
  return fallbackMilliseconds;
}

async function providerJson(url, env) {
  const upstream = upstreamFor(url, env);
  if (upstream.publicAsset) {
    throw new Error(`${upstream.provider} did not return JSON.`);
  }
  const cooldownUntil = _providerCooldowns.get(upstream.provider) ?? 0;
  if (cooldownUntil > Date.now()) {
    const remaining = Math.max(1, Math.ceil((cooldownUntil - Date.now()) / 1000));
    throw new ProxyError(
      429,
      `${upstream.provider} is temporarily rate limited.`,
      remaining,
    );
  }
  for (let attempt = 0; attempt < 3; attempt++) {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 10000);
    try {
      const response = await fetch(upstream.url, {
        method: 'GET',
        headers: upstream.headers,
        signal: controller.signal,
      });
      if (response.status === 429) {
        const delay = retryAfterMilliseconds(response.headers.get('Retry-After'));
        _providerCooldowns.set(upstream.provider, Date.now() + delay);
        throw new ProxyError(
          429,
          `${upstream.provider} is temporarily rate limited.`,
          Math.max(1, Math.ceil(delay / 1000)),
        );
      }
      if (!response.ok) {
        if (response.status >= 500 && attempt < 2) {
          await new Promise((resolve) => setTimeout(resolve, 200 * (2 ** attempt)));
          continue;
        }
        throw new ProxyError(
          502,
          `${upstream.provider} returned HTTP ${response.status}.`,
        );
      }
      const payload = await response.json();
      if (upstream.provider === 'API-Football' && payload?.errors) {
        const errors = payload.errors;
        const hasErrors = Array.isArray(errors)
          ? errors.length > 0
          : typeof errors === 'object'
            ? Object.keys(errors).length > 0
            : `${errors}`.trim() !== '';
        if (hasErrors) {
          const detail = JSON.stringify(errors).toLowerCase();
          if (/rate.?limit|too many requests|requests per minute|quota/.test(detail)) {
            const delay = 60000;
            _providerCooldowns.set(upstream.provider, Date.now() + delay);
            throw new ProxyError(
              429,
              `${upstream.provider} is temporarily rate limited.`,
              60,
            );
          }
          throw new Error(`${upstream.provider} returned a provider error.`);
        }
      }
      return payload;
    } catch (error) {
      if (error instanceof ProxyError) throw error;
      if (attempt === 2) {
        throw new Error(`${upstream.provider} is temporarily unavailable.`);
      }
      await new Promise((resolve) => setTimeout(resolve, 200 * (2 ** attempt)));
    } finally {
      clearTimeout(timeout);
    }
  }
  throw new Error(`${upstream.provider} is temporarily unavailable.`);
}

function dateSpan(from, to) {
  return (Date.parse(`${to}T00:00:00Z`) -
    Date.parse(`${from}T00:00:00Z`)) / 86400000;
}

function normalizeStatus(value) {
  const text = `${value ?? ''}`.toUpperCase();
  if (['FT', 'AET', 'PEN', 'FT_PEN', 'FINISHED', 'AWARDED', 'MATCH FINISHED'].includes(text)) {
    return 'done';
  }
  if (['IN_PLAY', 'INPLAY', 'LIVE', '1H', '2H', 'HT', 'ET', 'BT', 'P', 'BREAK', 'PAUSED'].includes(text) ||
      text.startsWith('INPLAY') || text.startsWith('EXTRA')) {
    return 'live';
  }
  if (['POSTPONED', 'CANCELLED', 'SUSPENDED', 'PST', 'CANC', 'ABD'].includes(text)) {
    return 'off';
  }
  return 'upcoming';
}

function normalizedTeam(value) {
  const text = `${value ?? ''}`.toLowerCase().normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/\b(fc|cf|afc|sc|sv|vfb|as|ac)\b/g, ' ')
    .replace(/[^a-z0-9]+/g, ' ').trim().replace(/\s+/g, ' ');
  const aliases = new Map([
    ['man city', 'manchester city'],
    ['man utd', 'manchester united'],
    ['man united', 'manchester united'],
    ['spurs', 'tottenham hotspur'],
    ['inter', 'inter milan'],
    ['atletico madrid', 'atletico madrid'],
  ]);
  return aliases.get(text) ?? text;
}

function validTimestamp(value) {
  if (typeof value === 'number' && Number.isFinite(value)) {
    const date = new Date(value * 1000);
    return Number.isNaN(date.valueOf()) ? null : date.toISOString();
  }
  if (typeof value !== 'string' || value.trim() === '') return null;
  const date = new Date(value);
  return Number.isNaN(date.valueOf()) ? null : date.toISOString();
}

function numericScore(value) {
  if (value === null || value === undefined || value === '') return null;
  const number = Number(value);
  return Number.isInteger(number) && number >= 0 ? number : null;
}

function leagueById(value, ids) {
  return Object.entries(ids).find(([, id]) => `${id}` === `${value}`)?.[0] ?? null;
}

function apiFootballGames(payload) {
  const rows = payload?.response;
  if (!Array.isArray(rows)) throw new Error('API-Football returned invalid fixtures.');
  return rows.flatMap((item) => {
    const league = leagueById(item?.league?.id, apiFootballLeagues);
    const time = validTimestamp(item?.fixture?.date);
    const home = item?.teams?.home;
    const away = item?.teams?.away;
    if (!league || !time || !home?.name || !away?.name) return [];
    return [{
      afId: Number(item?.fixture?.id) > 0 && Number.isInteger(Number(item?.fixture?.id))
        ? Number(item.fixture.id)
        : null,
      league,
      time,
      home: home.name,
      away: away.name,
      status: normalizeStatus(item.fixture?.status?.short),
      hg: numericScore(item.goals?.home),
      ag: numericScore(item.goals?.away),
      homeLogo: home.logo ?? null,
      awayLogo: away.logo ?? null,
      source: 'API-Football',
    }];
  });
}

function footballDataGames(payload) {
  const rows = payload?.matches;
  if (!Array.isArray(rows)) throw new Error('Football-Data returned invalid matches.');
  return rows.flatMap((item) => {
    const league = item?.competition?.code;
    const time = validTimestamp(item?.utcDate);
    const home = item?.homeTeam;
    const away = item?.awayTeam;
    if (!footballDataCompetitions.has(league) || !time || !home || !away) return [];
    return [{
      league,
      time,
      home: home.shortName ?? home.name ?? '?',
      away: away.shortName ?? away.name ?? '?',
      status: normalizeStatus(item.status),
      hg: numericScore(item.score?.fullTime?.home),
      ag: numericScore(item.score?.fullTime?.away),
      homeLogo: item.homeTeam?.crest ?? null,
      awayLogo: item.awayTeam?.crest ?? null,
      source: 'Football-Data.org',
    }];
  });
}

function sportmonksGames(payload) {
  const rows = payload?.data;
  if (!Array.isArray(rows)) throw new Error('Sportmonks returned invalid fixtures.');
  return rows.flatMap((item) => {
    const league = leagueById(item?.league_id, {
      PL: '8', PD: '564', SA: '384', BL1: '82', FL1: '301',
    });
    const time = validTimestamp(item?.starting_at_timestamp ?? item?.starting_at);
    const participants = Array.isArray(item?.participants) ? item.participants : [];
    const home = participants.find((team) => team?.meta?.location === 'home');
    const away = participants.find((team) => team?.meta?.location === 'away');
    if (!league || !time || !home?.name || !away?.name) return [];
    const goals = (side) => {
      const score = item?.scores?.find((entry) =>
        entry?.description === 'CURRENT' && entry?.score?.participant === side);
      return numericScore(score?.score?.goals);
    };
    return [{
      league,
      time,
      home: home.name,
      away: away.name,
      status: normalizeStatus(item?.state?.developer_name ?? item?.state?.short_name),
      hg: goals('home'),
      ag: goals('away'),
      homeLogo: home.image_path ?? null,
      awayLogo: away.image_path ?? null,
      source: 'Sportmonks',
    }];
  });
}

function sportsDbGames(payload) {
  const rows = payload?.events;
  if (rows !== null && rows !== undefined && !Array.isArray(rows)) {
    throw new Error('TheSportsDB returned invalid events.');
  }
  return (rows ?? []).flatMap((item) => {
    const league = leagueById(item?.idLeague, sportsDbLeagues);
    const time = validTimestamp(item?.strTimestamp);
    if (!league || !time || !item?.strHomeTeam || !item?.strAwayTeam) return [];
    return [{
      league,
      time,
      home: item.strHomeTeam,
      away: item.strAwayTeam,
      status: normalizeStatus(item.strStatus),
      hg: numericScore(item.intHomeScore),
      ag: numericScore(item.intAwayScore),
      homeLogo: item.strHomeTeamBadge ?? null,
      awayLogo: item.strAwayTeamBadge ?? null,
      source: 'TheSportsDB',
    }];
  });
}

function espnGames(payload, league, source = 'ESPN') {
  const rows = payload?.events;
  if (!Array.isArray(rows)) throw new Error('ESPN returned invalid scoreboard data.');
  return rows.flatMap((item) => {
    const competition = item?.competitions?.[0];
    const competitors = competition?.competitors ?? [];
    const home = competitors.find((team) => team.homeAway === 'home');
    const away = competitors.find((team) => team.homeAway === 'away');
    const time = validTimestamp(item?.date ?? competition?.date);
    if (!time || !home?.team?.displayName || !away?.team?.displayName) return [];
    return [{
      league,
      time,
      home: home.team.displayName,
      away: away.team.displayName,
      status: normalizeStatus(competition?.status?.type?.completed
        ? 'FINISHED'
        : competition?.status?.type?.state),
      hg: numericScore(home.score),
      ag: numericScore(away.score),
      homeLogo: home.team.logo ?? null,
      awayLogo: away.team.logo ?? null,
      source,
    }];
  });
}

function mergeGames(providerResults) {
  const games = [];
  for (const candidate of providerResults.flat()) {
    if (!candidate?.time || !candidate.home || !candidate.away) continue;
    const time = Date.parse(candidate.time);
    const existing = games.find((item) =>
      item.league === candidate.league &&
      normalizedTeam(item.home) === normalizedTeam(candidate.home) &&
      normalizedTeam(item.away) === normalizedTeam(candidate.away) &&
      Math.abs(Date.parse(item.time) - time) <= 6 * 60 * 60 * 1000);
    if (!existing) {
      games.push({ ...candidate, sources: [candidate.source] });
      continue;
    }
    if (existing.hg === null && candidate.hg !== null) existing.hg = candidate.hg;
    if (existing.ag === null && candidate.ag !== null) existing.ag = candidate.ag;
    existing.homeLogo ??= candidate.homeLogo;
    existing.awayLogo ??= candidate.awayLogo;
    // The first provider is authoritative for status and score. Fallbacks only
    // fill missing fields; stale fallback responses must never roll a match on.
    if (!existing.sources.includes(candidate.source)) existing.sources.push(candidate.source);
  }
  return games.sort((a, b) => Date.parse(b.time) - Date.parse(a.time));
}

async function apiFootballRange(from, to, env) {
  const perLeague = await Promise.all(Object.entries(apiFootballLeagues).map(async ([, league]) => {
    const pages = [];
    for (let page = 1; page <= 100; page++) {
      const payload = await providerJson(providerRoute('/v1/api-football/fixtures', {
        from, to, league, page,
      }), env);
      pages.push(payload);
      const total = Number(payload?.paging?.total ?? 1);
      if (page >= total) break;
      if (page === 100) throw new Error('API-Football pagination cap reached.');
    }
    return pages.flatMap(apiFootballGames);
  }));
  return perLeague.flat();
}

async function footballDataRange(from, to, env) {
  const games = [];
  const limit = 500;
  let offset = 0;
  for (let page = 0; page < 100; page++) {
    const payload = await providerJson(providerRoute('/v1/football-data/matches', {
      competitions: [...footballDataCompetitions].join(','),
      dateFrom: from,
      dateTo: to,
      limit,
      offset,
    }), env);
    games.push(...footballDataGames(payload));
    const count = Number(payload?.resultSet?.count ?? payload?.count ?? 0);
    const pageLength = payload.matches.length;
    if (pageLength < limit || count <= offset + pageLength) break;
    offset += pageLength;
    if (page === 99) throw new Error('Football-Data pagination cap reached.');
  }
  return games;
}

async function sportmonksRange(from, to, env) {
  const games = [];
  for (let page = 1; page <= 100; page++) {
    const payload = await providerJson(providerRoute('/v1/sportmonks/fixtures', {
      from,
      to,
      page,
    }), env);
    games.push(...sportmonksGames(payload));
    if (payload?.pagination?.has_more !== true) return games;
    if (page === 100) throw new Error('Sportmonks pagination cap reached.');
  }
  return games;
}

async function sportsDbRange(from, to, env) {
  const days = dateSpan(from, to);
  if (days <= 6) {
    const results = await Promise.all(Array.from({ length: days + 1 }, async (_, index) => {
      const date = new Date(Date.parse(`${from}T00:00:00Z`) + index * 86400000)
        .toISOString().slice(0, 10);
      return sportsDbGames(await providerJson(
        providerRoute('/v1/sportsdb/events', { date }),
        env,
      ));
    }));
    return results.flat();
  }

  const firstSeason = footballSeasonStartYear(from);
  const lastSeason = footballSeasonStartYear(to);
  const requests = [];
  for (let year = firstSeason; year <= lastSeason; year++) {
    const season = `${year}-${year + 1}`;
    for (const league of Object.keys(sportsDbLeagues)) {
      requests.push(providerJson(providerRoute('/v1/sportsdb/events-season', {
        league,
        season,
      }), env).then(sportsDbGames));
    }
  }
  const seasons = (await Promise.all(requests)).flat();
  return seasons.filter((game) => isInJakartaDateRange(game.time, from, to));
}

function footballSeasonStartYear(date) {
  const year = Number(date.slice(0, 4));
  const month = Number(date.slice(5, 7));
  return month >= 7 ? year : year - 1;
}

function isInJakartaDateRange(timestamp, from, to) {
  const parsed = Date.parse(timestamp);
  if (!Number.isFinite(parsed)) return false;
  const date = new Date(parsed + 7 * 60 * 60 * 1000).toISOString().slice(0, 10);
  return date >= from && date <= to;
}

async function espnDate(date, env) {
  const results = await Promise.all(Object.entries(espnLeagues).map(async ([league, id]) => {
    const payload = await providerJson(providerRoute('/v1/espn/scoreboard', {
      league: id,
      date,
    }), env);
    return espnGames(payload, league);
  }));
  return results.flat();
}

async function espnRange(from, to, env) {
  if (from === to) return espnDate(from, env);
  const firstYear = Number(from.slice(0, 4));
  const lastYear = Number(to.slice(0, 4));
  const requests = [];
  for (let year = firstYear; year <= lastYear; year++) {
    for (const [league, id] of Object.entries(espnLeagues)) {
      requests.push(providerJson(providerRoute('/v1/espn/scoreboard', {
        league: id,
        year: `${year}`,
      }), env).then((payload) => espnGames(payload, league)));
    }
  }
  return (await Promise.all(requests))
    .flat()
    .filter((game) => isInJakartaDateRange(game.time, from, to));
}

async function aggregateMatches(from, to, env) {
  const settled = await Promise.allSettled([
    apiFootballRange(from, to, env),
    footballDataRange(from, to, env),
    sportmonksRange(from, to, env),
    sportsDbRange(from, to, env),
    espnRange(from, to, env),
  ]);
  const names = ['API-Football', 'Football-Data.org', 'Sportmonks', 'TheSportsDB', 'ESPN'];
  const providerResults = [];
  const errors = [];
  const availableSources = [];
  let successfulSources = 0;
  for (let index = 0; index < settled.length; index++) {
    const result = settled[index];
    if (result.status === 'fulfilled') {
      providerResults.push(result.value);
      successfulSources++;
      availableSources.push(names[index]);
    } else {
      providerResults.push([]);
      errors.push(`${names[index]}: ${result.reason?.message ?? 'gagal terhubung'}`);
    }
  }
  if (successfulSources === 0) {
    const rateLimited = settled
      .filter((result) => result.status === 'rejected')
      .map((result) => result.reason)
      .filter((reason) => reason instanceof ProxyError && reason.status === 429);
    if (rateLimited.length > 0) {
      const retryAfter = Math.max(
        ...rateLimited.map((error) => error.retryAfterSeconds ?? 60),
      );
      throw new ProxyError(
        429,
        errors.join('\n') || 'Football providers are temporarily rate limited.',
        retryAfter,
      );
    }
    throw new Error(errors.join('\n') || 'Tidak ada provider pertandingan yang tersedia.');
  }
  return {
    games: mergeGames(providerResults),
    errors,
    successfulSources,
    availableSources,
    syncedAt: new Date().toISOString(),
  };
}

const _matchMemoryCache = new Map();
const _matchRefreshes = new Map();

async function readMatchCache(key) {
  try {
    if (globalThis.caches?.default) {
      const response = await globalThis.caches.default.match(new Request(key));
      if (response) return await response.json();
    }
  } catch { /* fall back to the isolate cache in local tests */ }
  return _matchMemoryCache.get(key) ?? null;
}

async function writeMatchCache(key, value) {
  _matchMemoryCache.set(key, value);
  if (_matchMemoryCache.size > 64) {
    _matchMemoryCache.delete(_matchMemoryCache.keys().next().value);
  }
  try {
    if (globalThis.caches?.default) {
      await globalThis.caches.default.put(new Request(key), new Response(JSON.stringify(value), {
        headers: {
          'Content-Type': 'application/json',
          'Cache-Control': 'public, max-age=86400',
        },
      }));
    }
  } catch { /* Cache API can be unavailable in local tests or evict entries. */ }
}

async function fetchAndCacheMatches(cacheKey, from, to, env) {
  if (_matchRefreshes.has(cacheKey)) return _matchRefreshes.get(cacheKey);
  const operation = aggregateMatches(from, to, env)
    .then(async (data) => {
      const cached = { ...data, _cachedAt: Date.now() };
      await writeMatchCache(cacheKey, cached);
      return cached;
    })
    .finally(() => _matchRefreshes.delete(cacheKey));
  _matchRefreshes.set(cacheKey, operation);
  return operation;
}

async function matchSnapshot(request, env, context) {
  const url = new URL(request.url);
  const { from, to } = dateRange(url, 'from', 'to', 366);
  const keyUrl = new URL(url.toString());
  keyUrl.pathname = '/v1/matches';
  keyUrl.search = '';
  keyUrl.searchParams.set('from', from);
  keyUrl.searchParams.set('to', to);
  keyUrl.searchParams.sort();
  const cacheKey = keyUrl.toString();
  const cached = await readMatchCache(cacheKey);
  const now = Date.now();
  const today = jakartaDate();
  const historical = to < today;
  const broadRange = dateSpan(from, to) > 7;
  const freshFor = historical
    ? 6 * 60 * 60 * 1000
    : broadRange ? 5 * 60 * 1000 : 30000;
  const maxStale = historical
    ? 7 * 24 * 60 * 60 * 1000
    : broadRange ? 2 * 60 * 60 * 1000 : 2 * 60 * 60 * 1000;
  const age = cached ? now - Number(cached._cachedAt ?? 0) : Number.POSITIVE_INFINITY;
  if (cached && age <= freshFor) {
    return { ...cached, cacheState: 'fresh' };
  }
  if (cached && age <= maxStale) {
    const refresh = fetchAndCacheMatches(cacheKey, from, to, env).catch(() => null);
    context?.waitUntil?.(refresh);
    return { ...cached, cacheState: 'stale' };
  }
  return { ...(await fetchAndCacheMatches(cacheKey, from, to, env)), cacheState: 'miss' };
}

async function checkRateLimit(request, env) {
  if (!env.LIMITER) return false;
  const limit = await env.LIMITER.limit({
    key: request.headers.get('CF-Connecting-IP') ?? 'unknown',
  });
  return limit.success;
}

function jakartaDate(offsetDays = 0) {
  const date = new Date(Date.now() + 7 * 60 * 60 * 1000 + offsetDays * 86400000);
  return date.toISOString().slice(0, 10);
}

async function serveMatches(request, env, context, cors) {
  if (!env.LIMITER) {
    return jsonResponse(503, { error: 'Worker rate limiter is not configured.' }, cors.headers);
  }
  if (!(await checkRateLimit(request, env))) {
    return jsonResponse(
      429,
      { error: 'Too many requests.' },
      { ...cors.headers, 'Retry-After': '30' },
    );
  }
  try {
    const result = await matchSnapshot(request, env, context);
    return jsonResponse(200, result, {
      ...cors.headers,
      'X-Fixturely-Cache': result.cacheState ?? 'unknown',
      'X-Fixturely-Synced-At': result.syncedAt ?? '',
    });
  } catch (error) {
    const status = error instanceof ProxyError ? error.status : 502;
    return jsonResponse(
      status,
      { error: error.message ?? 'Match data unavailable.' },
      {
        ...cors.headers,
        ...(error.retryAfterSeconds
          ? { 'Retry-After': `${error.retryAfterSeconds}` }
          : {}),
      },
    );
  }
}

function matchStream(request, env, context, cors) {
  if (!env.LIMITER) {
    return jsonResponse(503, { error: 'Worker rate limiter is not configured.' }, cors.headers);
  }
  const encoder = new TextEncoder();
  let timer;
  let closed = false;
  let previous = '';
  const stream = new ReadableStream({
    start(controller) {
      const publish = async () => {
        if (closed) return;
        try {
          const result = await matchSnapshot(request, env, context);
          if (closed) return;
          const payload = JSON.stringify(result);
          if (payload !== previous) {
            previous = payload;
            controller.enqueue(encoder.encode(`event: matches\ndata: ${payload}\n\n`));
          } else {
            controller.enqueue(encoder.encode(': keepalive\n\n'));
          }
        } catch (error) {
          if (closed) return;
          const payload = JSON.stringify({ error: error.message ?? 'Match data unavailable.' });
          controller.enqueue(encoder.encode(`event: unavailable\ndata: ${payload}\n\n`));
        }
      };
      void publish();
      timer = setInterval(() => void publish(), 15000);
      request.signal.addEventListener('abort', () => {
        closed = true;
        clearInterval(timer);
        try { controller.close(); } catch { /* already closed */ }
      }, { once: true });
    },
    cancel() {
      closed = true;
      clearInterval(timer);
    },
  });
  return new Response(stream, {
    status: 200,
    headers: {
      ...cors.headers,
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache, no-transform',
      'Connection': 'keep-alive',
      'X-Accel-Buffering': 'no',
    },
  });
}

export default {
  async fetch(request, env, context) {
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

    if (requestUrl.pathname === '/v1/matches') {
      return serveMatches(request, env, context, cors);
    }
    if (requestUrl.pathname === '/v1/matches/stream') {
      try {
        dateRange(requestUrl, 'from', 'to', 366);
      } catch (error) {
        return jsonResponse(error.status ?? 400, { error: error.message }, cors.headers);
      }
      if (!env.LIMITER) {
        return jsonResponse(503, { error: 'Worker rate limiter is not configured.' }, cors.headers);
      }
      if (!(await checkRateLimit(request, env))) {
        return jsonResponse(
          429,
          { error: 'Too many requests.' },
          { ...cors.headers, 'Retry-After': '30' },
        );
      }
      return matchStream(request, env, context, cors);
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
      const cooldownUntil = _providerCooldowns.get(upstream.provider) ?? 0;
      if (cooldownUntil > Date.now()) {
        const retryAfter = Math.max(
          1,
          Math.ceil((cooldownUntil - Date.now()) / 1000),
        );
        return jsonResponse(
          429,
          { error: `${upstream.provider} is temporarily rate limited.` },
          { ...cors.headers, 'Retry-After': `${retryAfter}` },
        );
      }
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
        return jsonResponse(
          429,
          { error: 'Too many requests.' },
          { ...cors.headers, 'Retry-After': '30' },
        );
      }
    }

    try {
      const response = await fetch(upstream.url, {
        method: 'GET',
        headers: upstream.headers,
      });
      if (!response.ok) {
        if (response.status === 429) {
          const delay = retryAfterMilliseconds(response.headers.get('Retry-After'));
          _providerCooldowns.set(upstream.provider, Date.now() + delay);
          return jsonResponse(
            429,
            { error: `${upstream.provider} is temporarily rate limited.` },
            {
              ...cors.headers,
              'Retry-After': `${Math.ceil(delay / 1000)}`,
            },
          );
        }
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

  async scheduled(controller, env, context) {
    const from = jakartaDate(-1);
    const to = jakartaDate(3);
    const cacheUrl = new URL(
      `${env.MATCH_CACHE_BASE_URL ?? 'https://fixturely-api.fixneww.workers.dev'}/v1/matches`,
    );
    cacheUrl.searchParams.set('from', from);
    cacheUrl.searchParams.set('to', to);
    const keyUrl = new URL(cacheUrl.toString());
    keyUrl.searchParams.sort();
    context.waitUntil(fetchAndCacheMatches(keyUrl.toString(), from, to, env).catch(() => null));
  },
};
