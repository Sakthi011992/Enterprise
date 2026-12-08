/** "::ffff:10.0.0.1" -> "10.0.0.1"; trims. */
export function normaliseIp(ip: string | undefined | null): string {
  const raw = (ip ?? '').trim();
  return raw.startsWith('::ffff:') ? raw.slice(7) : raw;
}

function ipv4ToInt(ip: string): number | null {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(ip);
  if (!m) return null;
  const parts = m.slice(1).map(Number);
  if (parts.some((p) => p > 255)) return null;
  return ((parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3]) >>> 0;
}

/**
 * Is `ip` allowed by the list? Entries are exact addresses (IPv4 or IPv6, compared as text) or IPv4 CIDR ranges
 * ("10.0.0.0/24"). An empty list allows everyone. A caller whose address is unknown is refused when a list exists.
 */
export function ipAllowed(ip: string | undefined | null, allowList: string[]): boolean {
  if (allowList.length === 0) return true;
  const addr = normaliseIp(ip);
  if (!addr) return false;
  const addrInt = ipv4ToInt(addr);
  for (const entry of allowList) {
    const e = entry.trim();
    if (!e) continue;
    const slash = e.indexOf('/');
    if (slash < 0) {
      if (normaliseIp(e) === addr) return true;
      continue;
    }
    const base = ipv4ToInt(e.slice(0, slash));
    const bits = Number(e.slice(slash + 1));
    if (base === null || addrInt === null || !Number.isInteger(bits) || bits < 0 || bits > 32) continue;
    const mask = bits === 0 ? 0 : (0xffffffff << (32 - bits)) >>> 0;
    if ((addrInt & mask) >>> 0 === (base & mask) >>> 0) return true;
  }
  return false;
}
