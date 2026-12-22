const ALLOWED_HOSTS = new Set([
  'www.youtube.com',
  'youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtubei.googleapis.com',
  'googlevideo.com',
  'i.ytimg.com',
  'yt3.ggpht.com',
  'suggestqueries.google.com',
  'sponsor.ajay.app',
  'api.lyrics.ovh',
]);

function isAllowedHost(hostname) {
  if (ALLOWED_HOSTS.has(hostname)) return true;
  if (hostname.endsWith('.googlevideo.com')) return true;
  if (hostname.endsWith('.youtube.com')) return true;
  if (hostname.endsWith('.ytimg.com')) return true;
  return false;
}

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, HEAD, OPTIONS',
  'Access-Control-Allow-Headers': '*',
};

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const reqUrl = new URL(request.url);
    if (reqUrl.pathname === '/health') {
      return new Response(
        JSON.stringify({ ok: true, service: 'musify-cf-proxy' }),
        {
          status: 200,
          headers: { ...CORS_HEADERS, 'content-type': 'application/json' },
        },
      );
    }

    if (env.PROXY_KEY) {
      const providedKey = request.headers.get('x-proxy-key');
      if (providedKey !== env.PROXY_KEY) {
        return new Response('Unauthorized', { status: 401, headers: CORS_HEADERS });
      }
    }

    const targetParam = reqUrl.searchParams.get('url');
    if (!targetParam) {
      return new Response('Missing ?url= parameter', {
        status: 400,
        headers: CORS_HEADERS,
      });
    }

    let targetUrl;
    try {
      targetUrl = new URL(targetParam);
    } catch {
      return new Response('Invalid target URL', {
        status: 400,
        headers: CORS_HEADERS,
      });
    }

    if (!['https:', 'http:'].includes(targetUrl.protocol) || !isAllowedHost(targetUrl.hostname)) {
      return new Response('Forbidden target host', {
        status: 403,
        headers: CORS_HEADERS,
      });
    }

    const forwardHeaders = new Headers();
    for (const [key, value] of request.headers.entries()) {
      const lower = key.toLowerCase();
      if (
        lower === 'host' ||
        lower === 'cf-connecting-ip' ||
        lower === 'cf-ipcountry' ||
        lower === 'cf-ray' ||
        lower === 'cf-visitor' ||
        lower === 'x-forwarded-for' ||
        lower === 'x-forwarded-proto' ||
        lower === 'x-proxy-key'
      ) {
        continue;
      }
      forwardHeaders.set(key, value);
    }

    const init = {
      method: request.method,
      headers: forwardHeaders,
      redirect: 'follow',
    };

    if (request.method !== 'GET' && request.method !== 'HEAD') {
      init.body = await request.arrayBuffer();
    }

    const upstream = await fetch(targetUrl.toString(), init);
    const responseHeaders = new Headers(upstream.headers);
    for (const [k, v] of Object.entries(CORS_HEADERS)) {
      responseHeaders.set(k, v);
    }

    return new Response(upstream.body, {
      status: upstream.status,
      statusText: upstream.statusText,
      headers: responseHeaders,
    });
  },
};
