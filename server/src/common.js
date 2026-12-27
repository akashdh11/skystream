/** A short answer of ours: `now` tells it from one of Cloudflare's own. */
export const answer = (body, status = 200) =>
  new Response(JSON.stringify({ now: Date.now(), ...body }), {
    status,
    headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
  });

export const refuse = (status, error, more) => answer({ error, ...more }, status);

const encoder = new TextEncoder();

const base64 = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');

export const unbase64 = (text) =>
  new TextDecoder().decode(Uint8Array.from(atob(text.replaceAll('-', '+').replaceAll('_', '/')), (c) => c.charCodeAt(0)));

/** SHA-256 of [text], base64url. */
export const hashOf = async (text) => base64(await crypto.subtle.digest('SHA-256', encoder.encode(text)));

/** HMAC-SHA256 of [text] with [secret], base64url. */
export async function keyedHashOf(secret, text) {
  const key = await crypto.subtle.importKey('raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return base64(await crypto.subtle.sign('HMAC', key, encoder.encode(text)));
}
