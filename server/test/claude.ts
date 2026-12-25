import { createHash, randomBytes } from 'node:crypto';

import { host, password } from './helpers.ts';

export const callback = 'https://claude.ai/api/mcp/auth_callback';

type Send = (path: string, init?: RequestInit) => Promise<Response>;

export const post = (send: Send, path: string, body: Record<string, string>) =>
  send(path, { method: 'POST', body: new URLSearchParams(body) });

export function newRequest(changes: Record<string, string> = {}) {
  const verifier = randomBytes(32).toString('base64url');
  const request = {
    response_type: 'code',
    client_id: 'claude-thu',
    redirect_uri: callback,
    code_challenge: createHash('sha256').update(verifier).digest('base64url'),
    code_challenge_method: 'S256',
    state: 'x&y',
    resource: `https://${host}/mcp`,
    ...changes,
  };
  return { verifier, request };
}

/** Bấm "Đăng nhập và cho phép", trả về địa chỉ được chuyển tới. */
export async function allow(
  send: Send,
  username: string,
  request: Record<string, string>,
) {
  const response = await post(send, '/oauth/authorize', {
    ...request,
    username,
    password,
    action: 'allow',
  });
  return new URL(response.headers.get('Location')!);
}

/** Đi hết các bước như Claude, trả về các chìa. */
export async function connect(send: Send, username: string) {
  const { verifier, request } = newRequest();
  const back = await allow(send, username, request);
  const response = await post(send, '/oauth/token', {
    grant_type: 'authorization_code',
    code: back.searchParams.get('code')!,
    code_verifier: verifier,
    client_id: request.client_id,
    redirect_uri: request.redirect_uri,
  });
  return (await response.json()) as {
    access_token: string;
    refresh_token: string;
  };
}
