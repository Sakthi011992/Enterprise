import { QueueMessageKind } from '@prisma/client';

export const QUEUE_WHATSAPP_PROVIDER = 'QUEUE_WHATSAPP_PROVIDER';
export const QUEUE_SMS_PROVIDER = 'QUEUE_SMS_PROVIDER';

export interface MessageProvider {
  readonly channel: 'WHATSAPP' | 'SMS';
  send(
    to: string,
    body: string,
    opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> },
  ): Promise<{ providerId: string }>;
}
