import { Injectable } from '@nestjs/common';
import { ChannelCredential, ChannelProvider } from '@prisma/client';
import { randomBytes } from 'node:crypto';
import { AuthUser } from '../../../common/decorators/current-user.decorator';
import { encrypt, isConfigured } from '../../../common/crypto/secret-box';
import { apiError } from '../../../common/filters/api-error';
import { PutCredentialsDto } from './dto/channels.dto';
import { ChannelsRepository } from './channels.repository';

export interface CredentialsView {
  provider: ChannelProvider;
  username: string | null;
  bizId: string | null;
  hasApiKey: boolean;
  webhookUrl: string;
}

/** The URL slugs of the providers that need credentials. */
const SLUGS: Record<string, ChannelProvider> = { urbanpiper: 'URBANPIPER' };

export function parseProviderSlug(slug: string): ChannelProvider {
  const provider = SLUGS[slug.toLowerCase()];
  if (!provider) throw apiError(400, 'PROVIDER_INVALID', 'Unknown provider');
  return provider;
}

export function slugOf(provider: ChannelProvider): string {
  return provider.toLowerCase();
}

/** `<PUBLIC_API_URL>/webhooks/channels/<provider>/<webhookToken>`; PUBLIC_API_URL includes the API prefix. */
export function webhookUrlFor(provider: ChannelProvider, token: string, env: Record<string, string | undefined> = process.env): string {
  const base = (env.PUBLIC_API_URL?.trim() || 'http://localhost:3000/api/v1').replace(/\/+$/, '');
  return `${base}/webhooks/channels/${slugOf(provider)}/${token}`;
}

const newToken = (): string => randomBytes(32).toString('hex');

/** Per-tenant provider credentials. The API key is write-only: sealed with secret-box, never returned. */
@Injectable()
export class CredentialsService {
  constructor(private repo: ChannelsRepository) {}

  async get(slug: string, auth: AuthUser): Promise<CredentialsView> {
    const provider = parseProviderSlug(slug);
    return this.view(await this.repo.getOrCreateCredential(auth.tenantId, provider, newToken()));
  }

  async put(slug: string, dto: PutCredentialsDto, auth: AuthUser): Promise<CredentialsView> {
    const provider = parseProviderSlug(slug);
    const apiKey = dto.apiKey?.trim();
    if (apiKey && !isConfigured()) {
      throw apiError(503, 'SECRET_KEY_MISSING', 'CHANNEL_SECRET_KEY is not configured on the server, so API keys cannot be stored');
    }
    const row = await this.repo.getOrCreateCredential(auth.tenantId, provider, newToken());
    const updated = await this.repo.updateCredential(row.id, {
      username: dto.username.trim(),
      ...(dto.bizId !== undefined ? { bizId: dto.bizId === null || dto.bizId.trim() === '' ? null : dto.bizId.trim() } : {}),
      ...(apiKey ? { apiKeyEnc: encrypt(apiKey) } : {}),
    });
    return this.view(updated);
  }

  /** A new webhook token: the old URL stops working at once. */
  async rotateWebhook(slug: string, auth: AuthUser): Promise<CredentialsView> {
    const provider = parseProviderSlug(slug);
    const row = await this.repo.getOrCreateCredential(auth.tenantId, provider, newToken());
    return this.view(await this.repo.updateCredential(row.id, { webhookToken: newToken() }));
  }

  private view(c: ChannelCredential): CredentialsView {
    return {
      provider: c.provider,
      username: c.username,
      bizId: c.bizId,
      hasApiKey: !!c.apiKeyEnc,
      webhookUrl: webhookUrlFor(c.provider, c.webhookToken),
    };
  }
}
