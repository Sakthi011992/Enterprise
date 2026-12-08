import { Injectable, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

/** Reads the PLATFORM_* and COST_PER_* settings. ConfigService when present, process.env otherwise (specs pass a fake). */
@Injectable()
export class PlatformConfig {
  constructor(@Optional() private readonly cfg?: ConfigService) {}

  get(key: string, fallback = ''): string {
    const v = this.cfg?.get<string>(key) ?? process.env[key];
    return v === undefined || v === null || v === '' ? fallback : String(v);
  }

  /** Signs platform access tokens. Falls back to the tenant access secret + ':platform' (still a different key). */
  jwtSecret(): string {
    const own = this.get('PLATFORM_JWT_SECRET');
    if (own) return own;
    return `${this.get('JWT_ACCESS_SECRET', 'change-me-access-secret')}:platform`;
  }

  /** Refresh tokens and login challenges derive from the platform secret so one setting rotates all of them. */
  refreshSecret(): string {
    return `${this.jwtSecret()}:refresh`;
  }

  challengeSecret(): string {
    return `${this.jwtSecret()}:challenge`;
  }

  /** Exact IPs and IPv4 CIDRs; empty = any. */
  allowedIps(): string[] {
    return this.get('PLATFORM_ALLOWED_IPS')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
  }

  legalName(): string {
    return this.get('PLATFORM_LEGAL_NAME', 'Platform Operator');
  }

  gstin(): string {
    return this.get('PLATFORM_GSTIN');
  }

  stateCode(): string {
    return this.get('PLATFORM_STATE_CODE', '33');
  }

  address(): string {
    return this.get('PLATFORM_ADDRESS');
  }

  /** Base URL of the web app, used in invite links (same variable as password reset links). */
  appBaseUrl(): string {
    return this.get('APP_BASE_URL', 'http://localhost:5173');
  }

  costPerWhatsapp(): number {
    return Number(this.get('COST_PER_WHATSAPP', '0.8')) || 0;
  }

  costPerAiCredit(): number {
    return Number(this.get('COST_PER_AI_CREDIT', '0.5')) || 0;
  }

  costPerSms(): number {
    return Number(this.get('COST_PER_SMS', '0.2')) || 0;
  }
}
