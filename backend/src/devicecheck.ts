/** Asks Apple whether a DeviceCheck token came from this team's app on a real device. */

interface AppleEnv { APPLE_TEAM_ID?: string; DEVICECHECK_KEY_ID?: string; DEVICECHECK_PRIVATE_KEY?: string }

const base64url = (data: ArrayBuffer | string) => {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

export async function appleJWT(env: AppleEnv, now = Date.now()): Promise<string> {
  const pem = (env.DEVICECHECK_PRIVATE_KEY ?? "").replace(/-----[^-]+-----|\s|\\n/g, "");
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = base64url(JSON.stringify({ alg: "ES256", kid: env.DEVICECHECK_KEY_ID }));
  const claims = base64url(JSON.stringify({ iss: env.APPLE_TEAM_ID, iat: Math.floor(now / 1000) }));
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${claims}`));
  return `${head}.${claims}.${base64url(signature)}`;
}

export async function isGenuineDevice(env: AppleEnv, token: string | undefined): Promise<boolean> {
  if (!token || !env.APPLE_TEAM_ID || !env.DEVICECHECK_KEY_ID || !env.DEVICECHECK_PRIVATE_KEY) return false;
  const jwt = await appleJWT(env);
  const body = JSON.stringify({ device_token: token, transaction_id: crypto.randomUUID(), timestamp: Date.now() });
  // Installs from Xcode use Apple's development server; TestFlight and the App Store use the main one.
  for (const host of ["api.devicecheck.apple.com", "api.development.devicecheck.apple.com"]) {
    const reply = await fetch(`https://${host}/v1/validate_device_token`, {
      method: "POST", headers: { Authorization: `Bearer ${jwt}`, "Content-Type": "application/json" }, body,
    });
    if (reply.ok) return true;
  }
  return false;
}
