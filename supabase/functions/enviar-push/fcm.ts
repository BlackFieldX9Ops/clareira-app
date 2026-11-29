// Envio pelo Firebase Cloud Messaging (API HTTP v1) com a conta de serviço do Firebase.
// Segredo FCM_SERVICE_ACCOUNT = conteúdo inteiro do JSON baixado em Firebase › Configurações › Contas de serviço.
let cache: { token: string; ate: number } | null = null;

const b64url = (b: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b as ArrayBuffer);
  let s = ""; for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

export async function jwtAssinado(conta: { client_email: string; private_key: string }, agora = Math.floor(Date.now() / 1000)) {
  const cab = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const corpo = b64url(JSON.stringify({ iss: conta.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: agora, exp: agora + 3600 }));
  const pem = conta.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const chave = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const ass = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", chave, new TextEncoder().encode(`${cab}.${corpo}`));
  return `${cab}.${corpo}.${b64url(ass)}`;
}

async function tokenAcesso(conta: any) {
  if (cache && cache.ate > Date.now() + 60_000) return cache.token;
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: await jwtAssinado(conta) }) });
  const j = await r.json(); if (!r.ok) throw new Error("FCM: falha ao autenticar: " + JSON.stringify(j));
  cache = { token: j.access_token, ate: Date.now() + j.expires_in * 1000 }; return cache.token;
}

// devolve "ok" | "invalido" (token velho: apagar) | "erro"
export async function enviarFcm(conta: any, token: string, a: { titulo: string; corpo: string; link: string; tag: string }) {
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${conta.project_id}/messages:send`, {
    method: "POST", headers: { authorization: `Bearer ${await tokenAcesso(conta)}`, "content-type": "application/json" },
    body: JSON.stringify({ message: { token, notification: { title: a.titulo, body: a.corpo }, data: { link: a.link },
      android: { priority: "high", notification: { tag: a.tag, color: "#1E6BFF" } } } }),
  });
  if (r.ok) return "ok";
  const t = await r.text();
  return r.status === 404 || /UNREGISTERED|INVALID_ARGUMENT/.test(t) ? "invalido" : (console.error("FCM", r.status, t), "erro");
}
